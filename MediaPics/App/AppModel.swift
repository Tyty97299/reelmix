import Foundation
import Photos
import UIKit
import SwiftUI
import Combine

enum RootTab: Hashable {
    case albums, settings
}

/// The one place that holds the live photo index, tagging progress, the albums and
/// the appearance choice. Albums are live views: they store photo IDs and are always
/// resolved against the current index.
@MainActor
final class AppModel: ObservableObject {
    let store: AssetIndexStore
    let albumStore: AlbumStore
    let speedEstimator = TaggingSpeedEstimator()

    @Published var selectedTab: RootTab = .albums
    @Published var authStatus: PHAuthorizationStatus = PhotoLibraryService.readStatus
    @Published var photos: [PHAsset] = []
    @Published var records: [String: AssetRecord] = [:]
    @Published var albums: [Album] = []
    @Published var scanUpdate: ScanUpdate?
    @Published var isScanning = false
    @Published var lastScanDate: Date?
    @Published var indexSizeBytes: Int64 = 0
    @Published var reindexingIDs: Set<String> = []
    @Published var appearance: Appearance = AppearanceStore.load()
    @Published var aiStatus: AppleIntelligenceStatus = .unknown
    @Published var showScan = false
    @Published var alertMessage: String?
    @Published var isBuildingAlbum = false
    @Published var buildNote: String?
    @Published var taggedRecordCount = 0

    private var didBootstrap = false
    private var scanTask: Task<Void, Never>?
    private var memoryObserver: NSObjectProtocol?
    private var foregroundObserver: NSObjectProtocol?
    private var libraryObserver: LibraryChangeObserver?
    private var isObservingLibrary = false
    private var autoResumeAfterMemoryWarning = false

    init(store: AssetIndexStore, albumStore: AlbumStore = AlbumStore()) {
        self.store = store
        self.albumStore = albumStore
    }

    var authorizedForLibrary: Bool {
        authStatus == .authorized || authStatus == .limited
    }

    var photoAssets: [PHAsset] { photos }

    var recordList: [AssetRecord] {
        records.values.sorted { lhs, rhs in
            let l = lhs.creationDate ?? .distantPast
            let r = rhs.creationDate ?? .distantPast
            if l != r { return l > r }
            return lhs.id < rhs.id
        }
    }

    /// Total photos in the library (videos are not counted).
    var photoCount: Int {
        if let update = scanUpdate, update.total > 0 || photos.isEmpty { return update.total }
        return photos.count
    }

    /// Tagged photos. Real count from the index and the running scan.
    var taggedCount: Int {
        if let update = scanUpdate { return min(update.total, max(update.tagged, 0)) }
        return min(photos.count, taggedRecordCount)
    }

    var taggingProgress: TaggingProgress {
        let total = photoCount
        let tagged = taggedCount
        let remaining = max(0, total - tagged)
        let eta = speedEstimator.etaSeconds(remaining: remaining)
        return TaggingProgress(total: total,
                               tagged: tagged,
                               isScanning: isScanning,
                               photosPerSecond: speedEstimator.photosPerSecond,
                               etaSeconds: eta)
    }

    /// The AI album button is enabled only when every photo is tagged.
    var gateAllowsAlbum: Bool {
        IndexGate.allowsAlbumCreation(total: photoCount, tagged: taggedCount)
    }

    var gateReason: String? {
        IndexGate.blockReason(total: photoCount, tagged: taggedCount)
    }

    // MARK: - Lifecycle

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        installObservers()
        let status = PhotoLibraryService.readStatus
        authStatus = status
        await loadAlbums()
        refreshAIStatus()
        if status == .authorized || status == .limited {
            await refreshLibrary(autoScan: true)
        }
    }

    private func installObservers() {
        memoryObserver = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleMemoryWarning() }
        }
        foregroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.resumeTaggingIfNeeded() }
        }
    }

    /// Memory warning: stop the scan cleanly (every photo is already saved), then resume by itself.
    func handleMemoryWarning() {
        guard isScanning else { return }
        autoResumeAfterMemoryWarning = true
        scanTask?.cancel()
    }

    /// Called on launch and when the app returns to the foreground: resumes tagging by itself.
    func resumeTaggingIfNeeded() {
        guard authorizedForLibrary, !isScanning else { return }
        guard PhotoLibraryService.readStatus == .authorized || PhotoLibraryService.readStatus == .limited else { return }
        let pending = photoCount == 0 || taggedCount < photoCount
        if pending && scanTask == nil {
            refreshAndScan()
        }
    }

    // MARK: - Permissions and library

    func requestPhotoAccess() {
        Task {
            let status = await PhotoLibraryService.requestReadAccess()
            authStatus = status
            if status == .authorized || status == .limited {
                await refreshLibrary(autoScan: true)
            }
        }
    }

    func openSettings() {
        PhotoLibraryService.openSettings()
    }

    func openLimitedPicker() {
        PhotoLibraryService.presentLimitedPicker()
    }

    func refreshLibrary(autoScan: Bool) async {
        let fetched = PhotoLibraryService.fetchPhotoAssets()
        photos = fetched
        let all = await store.allRecords()
        var map: [String: AssetRecord] = [:]
        for record in all { map[record.id] = record }
        records = map
        taggedRecordCount = IndexGate.taggedCount(records: map, photoIDs: fetched.map(\.localIdentifier))
        lastScanDate = await store.lastScanDate()
        indexSizeBytes = await store.indexSizeBytes()
        installLibraryObserverIfNeeded()
        if scanUpdate == nil {
            let pending = max(0, fetched.count - taggedRecordCount)
            scanUpdate = ScanUpdate(total: fetched.count,
                                    tagged: taggedRecordCount,
                                    scannedThisRun: 0,
                                    pendingAtStart: pending,
                                    isDone: pending == 0,
                                    wasCancelled: false)
        }
        if autoScan && taggedRecordCount < fetched.count {
            startScan()
        }
    }

    func refreshAndScan() {
        Task {
            await refreshLibrary(autoScan: true)
        }
    }

    private func installLibraryObserverIfNeeded() {
        guard !isObservingLibrary else { return }
        isObservingLibrary = true
        let observer = LibraryChangeObserver()
        observer.onChange = { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                await self.reloadFromIndexAfterLibraryChange()
            }
        }
        PHPhotoLibrary.shared().register(observer)
        libraryObserver = observer
    }

    private func reloadFromIndexAfterLibraryChange() async {
        guard authorizedForLibrary else { return }
        let fetched = PhotoLibraryService.fetchPhotoAssets()
        if fetched.count != photos.count {
            await refreshLibrary(autoScan: true)
        }
    }

    func refreshRecords() async {
        let all = await store.allRecords()
        var map: [String: AssetRecord] = [:]
        for record in all { map[record.id] = record }
        records = map
        taggedRecordCount = IndexGate.taggedCount(records: map, photoIDs: photos.map(\.localIdentifier))
        indexSizeBytes = await store.indexSizeBytes()
        lastScanDate = await store.lastScanDate()
    }

    // MARK: - Tagging

    func startScan() {
        guard !isScanning else { return }
        isScanning = true
        buildNote = nil
        let store = self.store
        scanTask = Task { [weak self] in
            let outcome = await ScanEngine.shared.scan(store: store) { update in
                Task { @MainActor [weak self] in
                    self?.apply(update)
                }
            }
            await self?.scanFinished(outcome)
        }
    }

    func cancelScan() {
        scanTask?.cancel()
    }

    private func apply(_ update: ScanUpdate) {
        let previous = scanUpdate
        scanUpdate = update
        taggedRecordCount = update.tagged
        if previous == nil || previous?.scannedThisRun != update.scannedThisRun {
            speedEstimator.record(tagged: update.tagged, at: Date())
        }
        if update.isDone || update.wasCancelled || update.paused {
            isScanning = false
        }
    }

    private func scanFinished(_ outcome: ScanOutcome) async {
        isScanning = false
        scanTask = nil
        await refreshRecords()
        if outcome.cancelled && autoResumeAfterMemoryWarning {
            autoResumeAfterMemoryWarning = false
            // Resume by itself after the memory warning frees memory.
            try? await Task.sleep(nanoseconds: 700_000_000)
            if !isScanning && taggedCount < photoCount { startScan() }
        }
        if outcome.paused {
            scanUpdate = ScanUpdate(total: outcome.total, tagged: outcome.tagged, scannedThisRun: 0, pendingAtStart: max(0, outcome.total - outcome.tagged), isDone: false, wasCancelled: false, paused: true)
        }
    }

    func reindexPhoto(id: String) {
        guard authorizedForLibrary else { return }
        reindexingIDs.insert(id)
        Task {
            let record = await ScanEngine.shared.reindex(id: id, store: store)
            reindexingIDs.remove(id)
            if let record {
                records[record.id] = record
                taggedRecordCount = IndexGate.taggedCount(records: records, photoIDs: photos.map(\.localIdentifier))
            }
        }
    }

    func rebuildIndex() {
        Task {
            await store.clear()
            scanUpdate = nil
            records = [:]
            taggedRecordCount = 0
            speedEstimator.reset()
            await refreshLibrary(autoScan: true)
        }
    }

    // MARK: - Albums

    func loadAlbums() async {
        albums = await albumStore.albums()
    }

    private func persistAlbums() {
        let snapshot = albums
        Task { await albumStore.save(snapshot) }
    }

    /// Live view: resolves the album's photo IDs against the current index.
    func albumPhotos(_ album: Album) -> [AlbumPhoto] {
        var result: [AlbumPhoto] = []
        for id in album.assetIDs {
            guard let record = records[id] else { continue }
            let parse = AlbumPromptParser.parse(album.prompt)
            result.append(AlbumPhoto(record: record, reason: AlbumSelector.reason(for: record, parse: parse), score: 0))
        }
        return result
    }

    func albumCoverID(_ album: Album) -> String? {
        if let coverID = album.coverID, records[coverID] != nil { return coverID }
        return album.assetIDs.first(where: { records[$0] != nil })
    }

    private func featureVectors(for records: [AssetRecord]) async -> [String: [Float]] {
        await store.featureVectors(for: records.filter { AlbumSelector.isPhotoOnly($0) })
    }

    /// Makes a new album from plain words. The gate is checked in AlbumBuilder too.
    @discardableResult
    func createAlbum(prompt: String, quantity: AlbumQuantity, orientation: AlbumOrientation) async -> String? {
        guard !isBuildingAlbum else { return nil }
        isBuildingAlbum = true
        buildNote = nil
        defer { isBuildingAlbum = false }
        await refreshRecords()
        let progress = taggingProgress
        if let reason = IndexGate.blockReason(total: progress.total, tagged: progress.tagged) {
            alertMessage = reason
            return nil
        }
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            alertMessage = "Type what kind of album you want first."
            return nil
        }
        let (parse, note) = await LocalIntelligence.interpret(trimmed)
        let vectors = await featureVectors(for: Array(records.values))
        let outcome = AlbumBuilder.build(prompt: trimmed,
                                         parse: parse,
                                         quantity: quantity,
                                         orientation: orientation,
                                         records: records,
                                         featureVectors: vectors,
                                         progress: progress,
                                         now: Date(),
                                         calendar: .current)
        switch outcome {
        case .blocked(let reason):
            alertMessage = reason
            return nil
        case .built(let album, _):
            albums.insert(album, at: 0)
            persistAlbums()
            if let fallback = album.fallbackLine {
                buildNote = fallback
            } else if let note {
                buildNote = note
            }
            return album.id
        }
    }

    @discardableResult
    func remixAlbum(id: String, prompt: String, quantity: AlbumQuantity, orientation: AlbumOrientation) async -> String? {
        guard !isBuildingAlbum else { return nil }
        guard let index = albums.firstIndex(where: { $0.id == id }) else { return nil }
        isBuildingAlbum = true
        buildNote = nil
        defer { isBuildingAlbum = false }
        await refreshRecords()
        let progress = taggingProgress
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            alertMessage = "Type what kind of album you want first."
            return nil
        }
        let (parse, note) = await LocalIntelligence.interpret(trimmed)
        let vectors = await featureVectors(for: Array(records.values))
        let outcome = AlbumBuilder.remix(album: albums[index],
                                         prompt: trimmed,
                                         parse: parse,
                                         quantity: quantity,
                                         orientation: orientation,
                                         records: records,
                                         featureVectors: vectors,
                                         progress: progress,
                                         now: Date(),
                                         calendar: .current)
        switch outcome {
        case .blocked(let reason):
            alertMessage = reason
            return nil
        case .built(let updated, _):
            albums[index] = updated
            persistAlbums()
            if let fallback = updated.fallbackLine {
                buildNote = fallback
            } else if let note {
                buildNote = note
            }
            return updated.id
        }
    }

    func renameAlbum(id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = albums.firstIndex(where: { $0.id == id }) else { return }
        albums[index].name = trimmed
        albums[index].updatedAt = Date()
        persistAlbums()
    }

    func deleteAlbum(id: String) {
        albums.removeAll { $0.id == id }
        persistAlbums()
    }

    // MARK: - Appearance and AI

    func setAppearance(_ value: Appearance) {
        appearance = value
        AppearanceStore.save(value)
    }

    func refreshAIStatus() {
        aiStatus = LocalIntelligence.status
    }
}
