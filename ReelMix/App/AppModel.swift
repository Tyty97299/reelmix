import Foundation
import Photos
import UIKit
import SwiftUI
import Combine

enum RootTab: Hashable {
    case library, templates, reels, settings
}

struct EditorExtras: Sendable {
    var request: ReelBuildRequest
}

struct EditorSession: Identifiable, Sendable {
    let id: UUID = UUID()
    let plan: ReelPlan
    let videoURL: URL
    let extras: EditorExtras
}

enum BuildOutcome: Sendable {
    case success(plan: ReelPlan, url: URL, missingImages: Int)
    case failure(String)
    case cancelled
}

/// The one place that holds library state, permissions, scan progress and high-level presentation.
@MainActor
final class AppModel: ObservableObject {
    let store: AssetIndexStore
    let speedHistory: BuildSpeedHistory

    @Published var selectedTab: RootTab = .library
    @Published var authStatus: PHAuthorizationStatus = PhotoLibraryService.readStatus
    @Published var assets: [PHAsset] = []
    @Published var records: [String: AssetRecord] = [:]
    @Published var trips: [Trip] = []
    @Published var scanUpdate: ScanUpdate?
    @Published var isScanning = false
    @Published var lastScanDate: Date?
    @Published var indexSizeBytes: Int64 = 0
    @Published var reindexingIDs: Set<String> = []
    @Published var datasetVersion = 0
    @Published var appearance: Appearance = AppearanceStore.load()
    @Published var aiStatus: AppleIntelligenceStatus = .unknown

    @Published var showMake = false
    @Published var makePrefill = ""
    @Published var showScan = false

    @Published var buildProgress: BuildProgressState?
    @Published var editorSession: EditorSession?
    @Published var pendingEditorSession: EditorSession?
    @Published var alertMessage: String?

    private var launchOpenMake = false
    private var launchOpenScan = false
    private var didBootstrap = false
    private var scanWorkTask: Task<Void, Never>?
    var buildTask: Task<BuildOutcome, Never>?
    private var libraryObserver: LibraryChangeObserver?
    private var isObservingLibrary = false
    private var foregroundObserver: NSObjectProtocol?
    private var aiStatusTask: Task<Void, Never>?
    private var aiStatusLoaded = false

    init(store: AssetIndexStore) {
        self.store = store
        self.speedHistory = BuildSpeedHistory.shared
        self.authStatus = PhotoLibraryService.readStatus
        parseLaunchArguments()

        let observer = LibraryChangeObserver()
        observer.onChange = { [weak self] in
            Task { @MainActor [weak self] in self?.libraryDidChange() }
        }
        libraryObserver = observer

        foregroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.appBecameActive() }
        }
        refreshLibrary()
    }

    // MARK: - Launch arguments (used by screenshots and tests)

    private func parseLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-reelmix.tab"), index + 1 < args.count {
            switch args[index + 1].lowercased() {
            case "templates": selectedTab = .templates
            case "reels": selectedTab = .reels
            case "settings": selectedTab = .settings
            case "library", "home": selectedTab = .library
            default: break
            }
        }
        if let index = args.firstIndex(of: "-reelmix.open"), index + 1 < args.count {
            switch args[index + 1].lowercased() {
            case "make": launchOpenMake = true
            case "scan": launchOpenScan = true
            default: break
            }
        }
        if let index = args.firstIndex(of: "-reelmix.prompt"), index + 1 < args.count {
            makePrefill = args[index + 1]
        }
    }

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        refreshLibrary()
        refreshAIStatus()
        await refreshFromStore()
        if launchOpenScan {
            launchOpenScan = false
            showScan = true
            startScan()
        }
        if launchOpenMake {
            launchOpenMake = false
            try? await Task.sleep(nanoseconds: 400_000_000)
            showMake = true
        }
    }

    // MARK: - Library

    var authorizedForLibrary: Bool {
        authStatus == .authorized || authStatus == .limited
    }

    var recordList: [AssetRecord] { Array(records.values) }

    func refreshLibrary() {
        let status = PhotoLibraryService.readStatus
        authStatus = status
        if status == .authorized || status == .limited {
            assets = PhotoLibraryService.fetchAllAssets()
        } else {
            assets = []
        }
        updateLibraryObserver()
    }

    private func updateLibraryObserver() {
        guard let observer = libraryObserver else { return }
        if authorizedForLibrary {
            guard !isObservingLibrary else { return }
            PHPhotoLibrary.shared().register(observer)
            isObservingLibrary = true
        } else if isObservingLibrary {
            PHPhotoLibrary.shared().unregisterChangeObserver(observer)
            isObservingLibrary = false
        }
    }

    /// Checks Apple Intelligence off the main thread once, so a slow model daemon can never freeze the UI.
    func refreshAIStatus(force: Bool = false) {
        if aiStatusTask != nil { return }
        if aiStatusLoaded && !force { return }
        aiStatusTask = Task.detached(priority: .utility) { [weak self] in
            let status = LocalIntelligence.status
            await MainActor.run {
                self?.aiStatus = status
                self?.aiStatusLoaded = true
                self?.aiStatusTask = nil
            }
        }
    }

    func refreshFromStore() async {
        let all = await store.allRecords()
        let last = await store.lastScanDate()
        let size = await store.indexSizeBytes()
        var map: [String: AssetRecord] = [:]
        for record in all { map[record.id] = record }
        // Recurring-face groups: a real on-device cluster of face prints, recomputed from the index.
        let faceVectors = await store.faceVectors(for: all.map { $0.id })
        if !faceVectors.isEmpty {
            let groups = PersonClusterer.assign(records: all, faceVectors: faceVectors)
            for (id, people) in groups {
                map[id]?.tags?.knownPeople = people
            }
        }
        records = map
        lastScanDate = last
        indexSizeBytes = size
        trips = TripDetector.detectTrips(records: all)
        datasetVersion += 1
    }

    func requestPhotoAccess() {
        guard authStatus == .notDetermined else {
            refreshLibrary()
            return
        }
        Task { @MainActor [weak self] in
            let status = await PhotoLibraryService.requestReadAccess()
            guard let self else { return }
            self.authStatus = status
            self.refreshLibrary()
            if status == .authorized || status == .limited {
                self.startScan()
            }
        }
    }

    func openLimitedPicker() {
        PhotoLibraryService.presentLimitedPicker()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self?.refreshLibrary()
        }
    }

    func openSettings() {
        PhotoLibraryService.openSettings()
    }

    func appBecameActive() {
        let previous = authStatus
        refreshLibrary()
        refreshAIStatus(force: true)
        let allowedNow = authStatus == .authorized || authStatus == .limited
        let wasAllowed = previous == .authorized || previous == .limited
        if allowedNow {
            if !wasAllowed || previous != authStatus {
                startScan()
            } else if !isScanning {
                checkForPendingAndScan()
            }
        }
    }

    private func libraryDidChange() {
        refreshLibrary()
        guard authorizedForLibrary else { return }
        if UIApplication.shared.applicationState == .active {
            checkForPendingAndScan()
        } else {
            BackgroundWork.scheduleIfNeeded(store: store)
        }
    }

    private func checkForPendingAndScan() {
        guard authorizedForLibrary, !isScanning else { return }
        let snapshot = assets
        Task { @MainActor [weak self] in
            guard let self else { return }
            let all = await self.store.allRecords()
            var byID: [String: AssetRecord] = [:]
            for record in all { byID[record.id] = record }
            let pending = snapshot.contains { asset in
                guard let record = byID[asset.localIdentifier] else { return true }
                return !record.isCurrent(forModificationDate: asset.modificationDate)
            }
            if pending && !self.isScanning {
                self.startScan()
            }
        }
    }

    // MARK: - Scan

    func startScan() {
        guard !isScanning else { return }
        let status = PhotoLibraryService.readStatus
        authStatus = status
        guard status == .authorized || status == .limited else {
            refreshLibrary()
            return
        }
        refreshLibrary()
        isScanning = true
        if scanUpdate == nil {
            scanUpdate = ScanUpdate(total: assets.count, indexed: records.count, scannedThisRun: 0, pendingAtStart: 0, isDone: false, wasCancelled: false)
        }
        scanWorkTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let outcome = await ScanEngine.shared.scan(store: self.store) { [weak self] update in
                Task { @MainActor [weak self] in self?.apply(scanUpdate: update) }
            }
            await self.finishScan(outcome)
        }
    }

    func cancelScan() {
        scanWorkTask?.cancel()
    }

    func apply(scanUpdate update: ScanUpdate) {
        scanUpdate = update
    }

    private func finishScan(_ outcome: ScanOutcome) async {
        await refreshFromStore()
        isScanning = false
        scanWorkTask = nil
        let pending = max(outcome.scanned, scanUpdate?.pendingAtStart ?? outcome.scanned)
        scanUpdate = ScanUpdate(total: outcome.total,
                                indexed: outcome.indexed,
                                scannedThisRun: outcome.scanned,
                                pendingAtStart: pending,
                                isDone: !outcome.cancelled && outcome.indexed >= outcome.total,
                                wasCancelled: outcome.cancelled)
        if outcome.cancelled || outcome.indexed < outcome.total {
            BackgroundWork.scheduleIfNeeded(store: store)
        } else {
            checkForPendingAndScan()
        }
    }

    func rebuildIndex() {
        guard !isScanning else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.store.clear()
            await self.refreshFromStore()
            self.scanUpdate = nil
            self.startScan()
        }
    }

    /// Re-indexes one photo from the detail screen and refreshes its real tags.
    func reindexPhoto(id: String) {
        guard authorizedForLibrary, !reindexingIDs.contains(id) else { return }
        reindexingIDs.insert(id)
        Task { @MainActor [weak self] in
            guard let self else { return }
            _ = await ScanEngine.shared.reindex(id: id, store: self.store)
            self.reindexingIDs.remove(id)
            await self.refreshFromStore()
        }
    }

    // MARK: - Presentation and settings

    func openMake(prefill: String = "") {
        makePrefill = prefill
        showMake = true
    }

    func presentPendingEditorIfNeeded() {
        guard !showMake, let pending = pendingEditorSession else { return }
        pendingEditorSession = nil
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 380_000_000)
            guard let self, self.editorSession == nil else { return }
            self.editorSession = pending
        }
    }

    func setAppearance(_ newValue: Appearance) {
        appearance = newValue
        AppearanceStore.save(newValue)
    }
}
