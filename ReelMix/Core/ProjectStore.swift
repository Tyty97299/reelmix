import Foundation
import Combine

/// One saved reel: the full plan plus a local copy of the rendered MP4 so it can be
/// reopened, re-edited and shared later even if Photos changes.
struct SavedReelProject: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var plan: ReelPlan
    var videoFileName: String
    var createdAt: Date
    var updatedAt: Date

    static let maxTitleLength = 44

    /// The user's words, or the template name when the prompt was empty.
    var promptLine: String {
        let trimmed = plan.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? plan.template.name : trimmed
    }

    /// Short single-line title for cards. Cuts on a word boundary when possible.
    var displayTitle: String {
        let raw = promptLine
        guard raw.count > Self.maxTitleLength else { return raw }
        let prefix = String(raw.prefix(Self.maxTitleLength))
        if let space = prefix.lastIndex(of: " "), prefix.distance(from: prefix.startIndex, to: space) > Self.maxTitleLength / 2 {
            return String(prefix[..<space]) + "…"
        }
        return String(raw.prefix(Self.maxTitleLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    var templateName: String { plan.template.name }
    var shotCount: Int { plan.shots.count }
    var duration: Double { plan.totalDuration }
    var engineLabel: String { plan.engine.label }
    var captionStyleName: String { plan.captionStyle.name }

    /// Rebuilds the request the Editor needs to swap shots and re-render this plan.
    var buildRequest: ReelBuildRequest {
        let intent = BuildIntent(rawText: plan.prompt,
                                 templateID: plan.templateID,
                                 count: plan.shots.count,
                                 filters: plan.filters,
                                 year: plan.year,
                                 dateStart: plan.dateStart,
                                 dateEnd: plan.dateEnd,
                                 tripQuery: plan.tripQuery,
                                 customHook: nil,
                                 engine: plan.engine)
        return ReelBuildRequest(prompt: plan.prompt,
                                intent: intent,
                                reference: nil,
                                referenceSummary: plan.referenceSummary,
                                meanShotSeconds: plan.meanShotSeconds)
    }
}

enum ProjectStoreError: LocalizedError {
    case missingVideo

    var errorDescription: String? {
        switch self {
        case .missingVideo: return "The rendered video file could not be found."
        }
    }
}

/// Stores saved reels as one small JSON index plus MP4 copies in Application Support.
/// No network, no Photos dependency; everything stays inside the app container.
struct ProjectStore: Sendable {
    static let defaultMaxProjects = 20

    let directory: URL
    let maxProjects: Int

    init(directory: URL? = nil, maxProjects: Int = 20) {
        if let directory {
            self.directory = directory.standardizedFileURL
        } else {
            let manager = FileManager.default
            let base = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? manager.temporaryDirectory
            self.directory = base.appendingPathComponent("ReelMix", isDirectory: true)
                .appendingPathComponent("Projects", isDirectory: true)
                .standardizedFileURL
        }
        self.maxProjects = max(1, maxProjects)
    }

    var indexURL: URL { directory.appendingPathComponent("projects.json") }
    var videosDirectory: URL { directory.appendingPathComponent("Videos", isDirectory: true) }

    func videoURL(for project: SavedReelProject) -> URL {
        videosDirectory.appendingPathComponent(project.videoFileName)
    }

    /// All stored entries, newest edit first, including ones whose video may be missing.
    func loadRaw() -> [SavedReelProject] {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([SavedReelProject].self, from: data) else { return [] }
        return decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Saved reels that have a playable local video copy, newest edit first.
    func load() -> [SavedReelProject] {
        loadRaw().filter { FileManager.default.fileExists(atPath: videoURL(for: $0).path) }
    }

    /// Saves or updates the project for this plan id and copies the rendered MP4 into the store.
    @discardableResult
    func save(plan: ReelPlan, videoURL sourceURL: URL, now: Date = Date()) throws -> SavedReelProject {
        let manager = FileManager.default
        try manager.createDirectory(at: videosDirectory, withIntermediateDirectories: true)
        var projects = loadRaw()
        let existing = projects.first { $0.id == plan.id || $0.plan.id == plan.id }
        let fileName = existing?.videoFileName ?? "\(plan.id.uuidString.lowercased()).mp4"
        let destination = videosDirectory.appendingPathComponent(fileName)
        let sourcePath = sourceURL.standardizedFileURL.path
        let destinationPath = destination.standardizedFileURL.path
        if sourcePath != destinationPath {
            guard manager.fileExists(atPath: sourcePath) else { throw ProjectStoreError.missingVideo }
            if manager.fileExists(atPath: destinationPath) {
                try manager.removeItem(at: destination)
            }
            try manager.copyItem(at: sourceURL, to: destination)
        }
        let project = SavedReelProject(id: plan.id,
                                       plan: plan,
                                       videoFileName: fileName,
                                       createdAt: existing?.createdAt ?? now,
                                       updatedAt: now)
        projects.removeAll { $0.id == project.id }
        projects.insert(project, at: 0)
        projects.sort { $0.updatedAt > $1.updatedAt }
        if projects.count > maxProjects {
            for dropped in projects[maxProjects...] {
                try? manager.removeItem(at: videoURL(for: dropped))
            }
            projects = Array(projects.prefix(maxProjects))
        }
        let data = try JSONEncoder().encode(projects)
        try data.write(to: indexURL, options: .atomic)
        return project
    }

    /// Deletes one saved reel and its local video copy.
    func delete(_ project: SavedReelProject) throws {
        let manager = FileManager.default
        var projects = loadRaw()
        projects.removeAll { $0.id == project.id }
        let data = try JSONEncoder().encode(projects)
        try data.write(to: indexURL, options: .atomic)
        let url = videoURL(for: project)
        if manager.fileExists(atPath: url.path) {
            try manager.removeItem(at: url)
        }
    }
}

/// App-wide saved reel list. Updates the Reels tab as soon as a build or edit saves.
final class ProjectLibrary: ObservableObject {
    static let shared = ProjectLibrary()

    @Published private(set) var projects: [SavedReelProject] = []
    private let store: ProjectStore

    init(store: ProjectStore = ProjectStore()) {
        self.store = store
        self.projects = store.load()
    }

    var directory: URL { store.directory }

    func videoURL(for project: SavedReelProject) -> URL {
        store.videoURL(for: project)
    }

    func hasSavedProject(id: UUID) -> Bool {
        projects.contains { $0.id == id }
    }

    @discardableResult
    func save(plan: ReelPlan, videoURL: URL) -> SavedReelProject? {
        do {
            let saved = try store.save(plan: plan, videoURL: videoURL)
            projects = store.load()
            return saved
        } catch {
            return nil
        }
    }

    func delete(_ project: SavedReelProject) {
        try? store.delete(project)
        projects = store.load()
    }

    func refresh() {
        projects = store.load()
    }
}
