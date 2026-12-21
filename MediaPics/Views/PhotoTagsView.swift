import SwiftUI
import Foundation
import Photos
import UIKit

private struct PhotoID: Identifiable {
    let id: String
}

/// Browses the local photo index. Rows show the real tags stored for each photo;
/// tapping one opens every tag, so the index can be checked by hand.
struct PhotoTagsBrowserView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selectedID: String?

    private var queryTrimmed: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var sortedRecords: [AssetRecord] {
        model.recordList.sorted { lhs, rhs in
            let l = lhs.creationDate ?? .distantPast
            let r = rhs.creationDate ?? .distantPast
            if l != r { return l > r }
            return lhs.id < rhs.id
        }
    }

    private var filtered: [AssetRecord] {
        let needle = queryTrimmed.lowercased()
        let base = sortedRecords
        guard !needle.isEmpty else { return Array(base.prefix(400)) }
        return base.filter { record in
            if record.tags?.allWords.contains(where: { $0.lowercased().contains(needle) }) == true { return true }
            return record.labels.contains { $0.lowercased().contains(needle) }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.medium) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Photo tags")
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                            Text("Every tag is real on-device Vision output, Photos metadata or a measured pixel value. Tags the AI is unsure about stay unknown.")
                                .font(Theme.TypeScale.secondary)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        TextField("Search tags: beach, golden hour, screenshot…", text: $query)
                            .font(Theme.TypeScale.bodyMedium)
                            .foregroundStyle(Theme.textPrimary)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .padding(12)
                            .chipSurface(cornerRadius: Theme.Radius.control)
                            .accessibilityLabel("Search tags")
                        if model.records.isEmpty {
                            Text("No photos are indexed yet. Open scan or rebuild the index first.")
                                .font(Theme.TypeScale.secondary)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text(queryTrimmed.isEmpty
                                 ? "Showing the latest \(min(400, sortedRecords.count)) of \(sortedRecords.count) indexed photos."
                                 : "\(filtered.count) photos match “\(queryTrimmed)”.")
                                .font(Theme.TypeScale.caption)
                                .foregroundStyle(Theme.textSecondary)
                            LazyVStack(spacing: Theme.Space.small) {
                                ForEach(filtered) { record in
                                    Button {
                                        selectedID = record.id
                                    } label: {
                                        tagRow(record)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("tagRow")
                                }
                            }
                        }
                    }
                    .padding(Theme.Space.screen)
                    .frame(maxWidth: Theme.Layout.maxContentWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 30)
                }
                .scrollIndicators(.hidden)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.accent)
                }
            }
            .sheet(item: Binding(get: { selectedID.map(PhotoID.init(id:)) }, set: { selectedID = $0?.id })) { item in
                PhotoDetailView(assetID: item.id)
            }
        }
    }

    private func tagRow(_ record: AssetRecord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let tags = record.tags, tags.subject != .unknown {
                    Image(systemName: tags.subject.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                Text(record.tags?.oneLine ?? "Not tagged yet")
                    .font(Theme.TypeScale.bodyMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text(dateWord(record.creationDate))
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            let extra = extraWords(record)
            if !extra.isEmpty {
                Text(extra)
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    private func extraWords(_ record: AssetRecord) -> String {
        guard let tags = record.tags else { return "" }
        var words: [String] = []
        words.append(contentsOf: tags.knownPeople)
        if let place = tags.placeName, !place.isEmpty { words.append(place) }
        if tags.season != .unknown { words.append(tags.season.label) }
        if tags.weather != .unknown { words.append(tags.weather.label) }
        words.append(contentsOf: tags.colors.prefix(2))
        if tags.tagVersion < PhotoTagger.version { words.append("older scan") }
        return words.joined(separator: " · ")
    }

    private func dateWord(_ date: Date?) -> String {
        guard let date else { return "no date" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMM yyyy"
        return formatter.string(from: date)
    }
}

/// Photo detail screen: the photo and every real tag the index holds for it, with a re-index button.
struct PhotoDetailView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let assetID: String
    @State private var image: UIImage?

    private var record: AssetRecord? { model.records[assetID] }
    private var tags: PhotoTags? { record?.tags }
    private var isReindexing: Bool { model.reindexingIDs.contains(assetID) }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.softBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.medium) {
                        photoCard
                        if let tags {
                            tagGroup("What it is", words: whatWords(tags))
                            tagGroup("People", words: peopleWords(tags))
                            tagGroup("Place", words: placeWords(tags))
                            tagGroup("When", words: whenWords(tags))
                            tagGroup("Weather look", words: weatherWords(tags))
                            tagGroup("Colours", words: tags.colors)
                            tagGroup("Mood", words: moodWords(tags))
                            tagGroup("Quality", words: qualityWords(tags))
                            tagGroup("Technical", words: technicalWords(tags, record: record))
                        } else {
                            Text("This photo has no tag set yet. Re-index it to build the real tags with Vision.")
                                .font(Theme.TypeScale.secondary)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(Theme.Space.card)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .solidCard()
                        }
                        SecondaryButton(title: isReindexing ? "Re-indexing..." : "Re-index this photo",
                                        systemImage: "arrow.clockwise",
                                        isEnabled: !isReindexing) {
                            model.reindexPhoto(id: assetID)
                        }
                        Text("Re-indexing runs the full on-device analysis again: Vision scene labels, faces, people, animals, text, colour, sharpness, exposure and a duplicate fingerprint.")
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(Theme.Space.screen)
                    .frame(maxWidth: Theme.Layout.maxContentWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 30)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Photo tags")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(Theme.TypeScale.headline)
                        .foregroundStyle(Theme.accent)
                }
            }
            .task(id: assetID) { await loadImage() }
        }
    }

    private var photoCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.tight) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 320)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.nested, style: .continuous))
            } else {
                SkeletonBlock(cornerRadius: Theme.Radius.nested).frame(height: 220)
            }
            if let tags {
                Text(tags.oneLine)
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Tag set version \(tags.tagVersion) · on-device Vision and measured pixels")
                    .font(Theme.TypeScale.caption)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Text("Not tagged yet")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
            }
        }
        .padding(Theme.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }

    @MainActor
    private func loadImage() async {
        image = nil
        if let asset = PhotoLibraryService.fetchAssetMap(ids: [assetID])[assetID] {
            image = await PhotoLibraryService.renderImage(for: asset, maxPixelSize: 1000)
        }
    }

    // MARK: - Tag sections

    @ViewBuilder
    private func tagGroup(_ title: String, words: [String]) -> some View {
        if !words.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.tight) {
                Text(title)
                    .font(Theme.TypeScale.label)
                    .foregroundStyle(Theme.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                            Text(word)
                                .font(Theme.TypeScale.secondaryMedium)
                                .foregroundStyle(Theme.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .chipSurface(cornerRadius: Theme.Radius.control)
                        }
                    }
                }
            }
            .padding(Theme.Space.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .solidCard()
        }
    }

    private func whatWords(_ tags: PhotoTags) -> [String] {
        if tags.subjects.isEmpty { return ["unknown"] }
        return tags.subjects.map(\.label)
    }

    private func peopleWords(_ tags: PhotoTags) -> [String] {
        var words: [String] = []
        if let count = tags.peopleCount {
            if count == 0 { words.append("no people") }
            else if count == 1 { words.append("1 person") }
            else { words.append("\(count) people") }
        } else {
            words.append("unknown count (a person was detected, no face)")
        }
        if !tags.knownPeople.isEmpty {
            for person in tags.knownPeople { words.append("\(person) (recurring face in your library)") }
        }
        return words
    }

    private func placeWords(_ tags: PhotoTags) -> [String] {
        guard let place = tags.placeName, !place.isEmpty else { return ["unknown (no location saved)"] }
        if let country = tags.country, !country.isEmpty, country.caseInsensitiveCompare(place) != .orderedSame {
            return ["\(place), \(country)"]
        }
        return [place]
    }

    private func whenWords(_ tags: PhotoTags) -> [String] {
        var words: [String] = []
        words.append(tags.timeOfDay == .unknown ? "time of day unknown" : tags.timeOfDay.label)
        words.append(tags.season == .unknown ? "season unknown" : tags.season.label)
        if let record = record, let date = record.creationDate {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "d MMM yyyy, HH:mm"
            words.append(formatter.string(from: date))
        }
        return words
    }

    private func weatherWords(_ tags: PhotoTags) -> [String] {
        tags.weather == .unknown ? ["unknown"] : [tags.weather.label]
    }

    private func moodWords(_ tags: PhotoTags) -> [String] {
        tags.mood == .unknown ? ["unknown"] : ["\(tags.mood.label) (from scene and colour)"]
    }

    private func qualityWords(_ tags: PhotoTags) -> [String] {
        var words: [String] = tags.quality.map(\.label)
        if let sharpness = tags.sharpness { words.append(String(format: "sharpness %.2f of 1", sharpness)) }
        if let exposure = tags.exposure { words.append(String(format: "exposure %.2f of 1", exposure)) }
        if words.isEmpty { words.append("not measured") }
        return words
    }

    private func technicalWords(_ tags: PhotoTags, record: AssetRecord?) -> [String] {
        var words: [String] = []
        if !tags.orientation.isEmpty { words.append(tags.orientation) }
        if let record {
            words.append("\(record.pixelWidth)×\(record.pixelHeight)")
        }
        if tags.isVideo { words.append(tags.isScreenRecording ? "screen recording" : "video") }
        if let hex = tags.dominantHex { words.append("dominant colour \(hex)") }
        if let fingerprint = tags.fingerprint { words.append("fingerprint \(fingerprint)") }
        return words
    }
}
