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
    let personNameStore: PersonNameStore
    let speedEstimator = TaggingSpeedEstimator()
    let tagCache = TagCacheStore()

    @Published var selectedTab: RootTab = .albums
    @Published var authStatus: PHAuthorizationStatus = PhotoLibraryService.readStatus
    @Published var photos: [PHAsset] = []
    @Published var records: [String: AssetRecord] = [:]
    @Published var albums: [Album] = []
    @Published var personNames: [String: String] = [:]
    @Published var personMerges: [String: String] = [:]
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
    private let albumOpenCache = AlbumOpenCache()
    private var persistTask: Task<Void, Never>?

    init(store: AssetIndexStore, albumStore: AlbumStore = AlbumStore(), personNameStore: PersonNameStore = PersonNameStore()) {
        self.store = store
        self.albumStore = albumStore
        self.personNameStore = personNameStore
        // Show the real progress line and time left at once on a second launch,
        // from the cached tags and speed saved on this iPhone.
        if let snapshot = tagCache.load() {
            self.scanUpdate = snapshot.scanUpdate
            self.taggedRecordCount = snapshot.tagged
        }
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
        let updateTotal = scanUpdate?.total ?? 0
        if photos.isEmpty { return updateTotal }
        return max(photos.count, updateTotal)
    }

    /// Tagged photos. Real count from the index and the running scan.
    var taggedCount: Int {
        if isScanning, let update = scanUpdate { return min(update.total, max(update.tagged, 0)) }
        return min(photoCount, max(taggedRecordCount, 0))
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
        await loadPersonNames()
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
        map = await applyPersonGroups(to: map)
        records = map
        taggedRecordCount = IndexGate.taggedCount(records: map,
                                                  photoIDs: fetched.map(\.localIdentifier),
                                                  modificationDates: modificationDates(for: fetched))
        lastScanDate = await store.lastScanDate()
        indexSizeBytes = await store.indexSizeBytes()
        installLibraryObserverIfNeeded()
        // Always refresh the gate snapshot so a changed photo or a new photo cannot
        // leave an old total or an old tagged count behind.
        if !isScanning {
            let pending = max(0, fetched.count - taggedRecordCount)
            scanUpdate = ScanUpdate(total: fetched.count,
                                    tagged: taggedRecordCount,
                                    scannedThisRun: 0,
                                    pendingAtStart: pending,
                                    isDone: pending == 0,
                                    wasCancelled: false)
            tagCache.save(total: fetched.count, tagged: taggedRecordCount, pendingAtStart: pending)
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

    private func modificationDates(for assets: [PHAsset]) -> [String: Date?] {
        var values: [String: Date?] = [:]
        for asset in assets { values[asset.localIdentifier] = asset.modificationDate }
        return values
    }

    private func recomputeTaggedCount() {
        taggedRecordCount = IndexGate.taggedCount(records: records,
                                                  photoIDs: photos.map(\.localIdentifier),
                                                  modificationDates: modificationDates(for: photos))
    }

    func refreshRecords() async {
        let all = await store.allRecords()
        var map: [String: AssetRecord] = [:]
        for record in all { map[record.id] = record }
        map = await applyPersonGroups(to: map)
        records = map
        recomputeTaggedCount()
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
            tagCache.save(total: update.total, tagged: update.tagged, pendingAtStart: update.pendingAtStart)
        }
        if update.isDone || update.wasCancelled || update.paused {
            isScanning = false
        }
    }

    private func scanFinished(_ outcome: ScanOutcome) async {
        isScanning = false
        scanTask = nil
        await refreshRecords()
        tagCache.save(total: outcome.total, tagged: outcome.tagged, pendingAtStart: max(0, outcome.total - outcome.tagged))
        if outcome.cancelled && autoResumeAfterMemoryWarning {
            autoResumeAfterMemoryWarning = false
            // Resume by itself after the memory warning frees memory.
            try? await Task.sleep(nanoseconds: 700_000_000)
            if !isScanning && taggedCount < photoCount { startScan() }
        }
        if outcome.paused {
            scanUpdate = ScanUpdate(total: outcome.total, tagged: outcome.tagged, scannedThisRun: 0, pendingAtStart: max(0, outcome.total - outcome.tagged), isDone: false, wasCancelled: false, paused: true)
        } else if !outcome.cancelled && authorizedForLibrary && !IndexGate.allowsAlbumCreation(total: photoCount, tagged: taggedCount) {
            // New or changed photos arrived during the scan: tag them without a restart.
            startScan()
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
                recomputeTaggedCount()
            }
        }
    }

    func rebuildIndex() {
        Task {
            await store.clear()
            tagCache.clear()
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
        let previous = persistTask
        persistTask = Task {
            if let previous {
                await previous.value
            }
            await albumStore.save(snapshot)
        }
    }

    /// Waits for the pending album save, then reloads the gallery from the store so a
    /// new selection album and updated photo counts show at once when an album closes.
    func reloadAlbumsFromStore() async {
        await persistTask?.value
        albums = await albumStore.albums()
        albumOpenCache.invalidate()
    }

    /// Gives recurring faces the same stable person id ("Person 1", "Person 2"...) from the
    /// on-device face feature prints. Photos with no face vector keep their tags unchanged.
    private func applyPersonGroups(to map: [String: AssetRecord]) async -> [String: AssetRecord] {
        let faceIDs = map.values.filter { $0.hasFace && $0.faceCount > 0 }.map(\.id)
        guard !faceIDs.isEmpty else { return PersonNameBook.applying(names: personNames, merges: personMerges, to: map) }
        let vectors = await store.faceVectors(for: faceIDs)
        guard !vectors.isEmpty else { return PersonNameBook.applying(names: personNames, merges: personMerges, to: map) }
        let grouped = PersonClusterer.groupedRecords(Array(map.values), faceVectors: vectors)
        var result = map
        for record in grouped { result[record.id] = record }
        return PersonNameBook.applying(names: personNames, merges: personMerges, to: result)
    }

    // MARK: - People (local names)

    /// UI tests that pass `-mediapics.peopleFixture` get two local demo face groups so
    /// the merge sheet can be exercised on the synthetic sample library. Normal runs
    /// always use the real clustered face groups only.
    private var usesPeopleFixture: Bool {
        ProcessInfo.processInfo.arguments.contains("-mediapics.peopleFixture")
    }

    private var fixturePeopleRecords: [AssetRecord] {
        func make(_ id: String, people: [String]) -> AssetRecord {
            var tags = PhotoTags()
            tags.subject = .selfie
            tags.subjects = [.selfie, .person]
            tags.peopleCount = 1
            tags.knownPeople = people
            tags.faces = 1
            return AssetRecord(id: id,
                               labels: ["selfie", "portrait", "person"],
                               hasFace: true,
                               hasPerson: true,
                               faceCount: 1,
                               tags: tags)
        }
        return [
            make("fixture-person-1-a", people: ["Person 1"]),
            make("fixture-person-1-b", people: ["Person 1"]),
            make("fixture-person-2-a", people: ["Person 2"]),
            make("fixture-person-2-b", people: ["Person 2"]),
            make("fixture-person-2-c", people: ["Person 2"])
        ]
    }

    /// Face groups the app already made, with local names, merges and photo counts.
    var personGroups: [PersonGroup] {
        if usesPeopleFixture {
            let prepared = PersonNameBook.applying(names: personNames, merges: personMerges, to: fixturePeopleRecords)
            return PersonNameBook.groups(records: prepared, names: personNames, merges: personMerges)
        }
        return PersonNameBook.groups(records: Array(records.values), names: personNames, merges: personMerges)
    }

    private func loadPersonNames() async {
        personNames = await personNameStore.names()
        personMerges = await personNameStore.merges()
    }

    private func applyPersonNamesToRecords() {
        records = PersonNameBook.applying(names: personNames, merges: personMerges, to: records)
        albumOpenCache.invalidate()
    }

    /// Gives one face group a local name. The name is stored only on this iPhone.
    func setPersonName(personID: String, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            forgetPersonName(personID: personID)
            return
        }
        personNames[personID] = trimmed
        applyPersonNamesToRecords()
        Task { await personNameStore.setName(trimmed, for: personID) }
    }

    /// Forgets the local name. The face group keeps its stable id.
    func forgetPersonName(personID: String) {
        guard personNames[personID] != nil else { return }
        personNames.removeValue(forKey: personID)
        applyPersonNamesToRecords()
        Task { await personNameStore.removeName(for: personID) }
    }

    /// Joins two face groups that are the same person into one group with one name.
    /// The merge and name are saved on this iPhone in MediaPics/people.json, so the
    /// merged photos keep their name in prompts and reason lines after a relaunch.
    func mergePersonGroups(primaryID: String, secondaryID: String, name: String) {
        let updated = PersonNameBook.merged(names: personNames,
                                            merges: personMerges,
                                            primaryID: primaryID,
                                            secondaryID: secondaryID,
                                            name: name)
        personNames = updated.names
        personMerges = updated.merges
        applyPersonNamesToRecords()
        Task { await personNameStore.merge(primaryID: primaryID, secondaryID: secondaryID, name: name) }
    }

    /// Live view: resolves the album's photo IDs against the current index, in the
    /// owner's drag order, with the short tag line that says why each photo is here.
    /// The resolved list is cached, so reopening the same album is instant and never
    /// triggers a tag pass.
    func albumPhotos(_ album: Album) -> [AlbumPhoto] {
        albumOpenCache.photos(for: album, records: records, calendar: .current).photos
    }

    func albumCoverID(_ album: Album) -> String? {
        if let manual = album.manualCoverID, album.assetIDs.contains(manual), records[manual] != nil { return manual }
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
        // One timestamp for parsing, naming and the saved album, so the same prompt and
        // library always give the same album.
        let now = Date()
        let calendar = Calendar.current
        let (parse, note) = await LocalIntelligence.interpret(trimmed, now: now, calendar: calendar)
        let vectors = await featureVectors(for: Array(records.values))
        let outcome = AlbumBuilder.build(prompt: trimmed,
                                         parse: parse,
                                         quantity: quantity,
                                         orientation: orientation,
                                         records: records,
                                         featureVectors: vectors,
                                         progress: progress,
                                         now: now,
                                         calendar: calendar)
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
        let now = Date()
        let calendar = Calendar.current
        let (_, note) = await LocalIntelligence.interpret(trimmed, now: now, calendar: calendar)
        let vectors = await featureVectors(for: Array(records.values))
        let outcome = AlbumBuilder.remix(album: albums[index],
                                         prompt: trimmed,
                                         quantity: quantity,
                                         orientation: orientation,
                                         records: records,
                                         featureVectors: vectors,
                                         progress: progress,
                                         now: now,
                                         calendar: calendar)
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

    /// Removes one photo from a live album. Counts, cover and fallback line stay in step.
    func removePhotoFromAlbum(albumID: String, photoID: String) {
        guard let index = albums.firstIndex(where: { $0.id == albumID }) else { return }
        albums[index] = AlbumEditor.removing(album: albums[index], photoID: photoID, records: records)
        persistAlbums()
    }

    /// Adds photos picked by hand from the library; they stay in even when they score low.
    func addPhotosToAlbum(albumID: String, photoIDs: [String]) {
        guard let index = albums.firstIndex(where: { $0.id == albumID }) else { return }
        albums[index] = AlbumEditor.adding(album: albums[index], photoIDs: photoIDs, records: records)
        persistAlbums()
    }

    /// Sets a cover chosen by the owner.
    func setAlbumCover(albumID: String, photoID: String) {
        guard let index = albums.firstIndex(where: { $0.id == albumID }) else { return }
        albums[index] = AlbumEditor.settingCover(album: albums[index], photoID: photoID, records: records)
        persistAlbums()
    }

    /// Moves one photo to a new story position from drag to reorder.
    func movePhotoInAlbum(albumID: String, photoID: String, toIndex: Int) {
        guard let index = albums.firstIndex(where: { $0.id == albumID }) else { return }
        albums[index] = AlbumEditor.moving(album: albums[index], photoID: photoID, toIndex: toIndex, records: records)
        persistAlbums()
    }

    /// True when the owner can undo the last edit of this album.
    func canUndoAlbumEdit(_ albumID: String) -> Bool {
        albums.first(where: { $0.id == albumID })?.canUndoEdit ?? false
    }

    /// How many removed photos can be restored in this album.
    func removedPhotoCount(_ albumID: String) -> Int {
        albums.first(where: { $0.id == albumID })?.removedCount ?? 0
    }

    /// Reverses the last album edit (remove, add, cover, reorder or restore removed).
    func undoAlbumEdit(albumID: String) {
        guard let index = albums.firstIndex(where: { $0.id == albumID }) else { return }
        albums[index] = AlbumEditor.undoing(album: albums[index])
        persistAlbums()
    }

    /// Brings every removed photo back into the current album.
    func restoreRemovedPhotos(albumID: String) {
        guard let index = albums.firstIndex(where: { $0.id == albumID }) else { return }
        albums[index] = AlbumEditor.restoringRemoved(album: albums[index], records: records)
        persistAlbums()
    }

    /// Photos in the library that are not in the album yet. Matching photos come first,
    /// then the rest of the library, so any photo can be added by hand.
    func albumCandidateIDs(_ album: Album) -> [String] {
        AlbumEditor.candidateIDs(for: album, records: records)
    }

    func renameAlbum(id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = albums.firstIndex(where: { $0.id == id }) else { return }
        albums[index].name = trimmed
        albums[index].updatedAt = Date()
        persistAlbums()
    }

    /// Makes a new album from photos selected in the gallery. Every photo is pinned,
    /// so a later remix never drops a hand-picked photo.
    @discardableResult
    func createAlbumFromSelection(photoIDs: [String], name: String, now: Date = Date()) -> String? {
        var unique: [String] = []
        for id in photoIDs {
            guard !unique.contains(id), let record = records[id], AlbumSelector.isPhotoOnly(record) else { continue }
            unique.append(id)
        }
        guard !unique.isEmpty else {
            alertMessage = "Choose at least one photo first."
            return nil
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? "My picked photos" : trimmed
        var album = Album(id: UUID().uuidString,
                          name: title,
                          prompt: title,
                          quantityLower: unique.count,
                          quantityUpper: unique.count,
                          orientation: .any,
                          assetIDs: unique,
                          coverID: unique.first,
                          targetCount: unique.count,
                          fallbackLine: nil,
                          understoodLine: "\(unique.count) hand-picked photos",
                          createdAt: now,
                          updatedAt: now,
                          remixCount: 0)
        album.pinnedIDs = unique
        albums.insert(album, at: 0)
        persistAlbums()
        albumOpenCache.invalidate(albumID: album.id)
        return album.id
    }

    func deleteAlbum(id: String) {
        albums.removeAll { $0.id == id }
        persistAlbums()
    }

    /// Live albums: on open, adds new matching photos that arrived in Photos since the
    /// album was built. The album shows a small "N new" chip until it is dismissed.
    func refreshLiveAlbum(albumID: String) async {
        await refreshRecords()
        guard let index = albums.firstIndex(where: { $0.id == albumID }) else { return }
        let updated = AlbumBuilder.refreshLive(album: albums[index], records: records, now: Date(), calendar: .current)
        guard updated != albums[index] else { return }
        albums[index] = updated
        persistAlbums()
        albumOpenCache.invalidate(albumID: albumID)
    }

    /// Dismisses the "N new" chip and keeps the album exactly as it was before the new photos.
    func dismissNewPhotos(albumID: String) {
        guard let index = albums.firstIndex(where: { $0.id == albumID }) else { return }
        albums[index] = AlbumBuilder.dismissNewPhotos(album: albums[index], records: records, now: Date(), calendar: .current)
        persistAlbums()
        albumOpenCache.invalidate(albumID: albumID)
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
