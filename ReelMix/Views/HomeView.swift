import SwiftUI
import Photos
import UIKit

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Layout.gallerySpacing), count: Theme.Layout.gridColumns)

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.large) {
                    header
                    if model.authStatus == .notDetermined {
                        firstRunCard
                    } else if model.authStatus == .denied || model.authStatus == .restricted {
                        deniedCard
                    } else {
                        if model.authStatus == .limited { limitedBanner }
                        heroCard
                        scanBanner
                        gallerySection
                    }
                }
                .padding(.horizontal, Theme.Space.screen)
                .padding(.top, Theme.Space.medium)
                .padding(.bottom, 120)
                .frame(maxWidth: Theme.Layout.maxContentWidth)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            if model.authorizedForLibrary {
                floatingPlus
            }
        }
        .background(Theme.softBackground.ignoresSafeArea())
        .onAppear {
            if model.authorizedForLibrary && model.assets.isEmpty {
                model.refreshLibrary()
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Space.small) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ReelMix")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Your photos, cut into something worth posting.")
                    .font(Theme.TypeScale.secondary)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            BadgePill(text: "On-device", systemImage: "lock.fill", tint: Theme.accent)
        }
    }

    // MARK: - First run and permission states

    private var firstRunCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.medium) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 64, height: 64)
                .background(Circle().fill(Theme.accentSoft))
                .accessibilityHidden(true)
            Text("Turn your photos into reels")
                .font(Theme.TypeScale.title2)
                .foregroundStyle(Theme.textPrimary)
            Text("ReelMix looks through your library on this iPhone, finds your best shots and cuts a short vertical video. Nothing is uploaded and no account is needed.")
                .font(Theme.TypeScale.body)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: Theme.Space.small) {
                bullet("eye.fill", "Reads scenes, faces, animals and quality with Apple's Vision")
                bullet("wand.and.stars", "Picks the shots and adds motion, captions and a grade")
                bullet("lock.fill", "Photo access is only used to read and save your photos")
            }
            PrimaryButton(title: "Allow Photo Access", systemImage: "photo.badge.plus") {
                model.requestPhotoAccess()
            }
            Text("You can change photo access any time in Settings.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(Theme.Space.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card)
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.small) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Theme.accentSoft))
            Text(text)
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var deniedCard: some View {
        VStack(spacing: Theme.Space.small) {
            EmptyStateView(symbol: "lock.fill",
                           sentence: "Photo access is off. Turn it on in Settings to pick photos for your reels.",
                           buttonTitle: "Open Settings") {
                model.openSettings()
            }
            Text("In Settings, tap Photos and choose Full Access.")
                .font(Theme.TypeScale.caption)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .solidCard()
    }

    private var limitedBanner: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(spacing: Theme.Space.tight) {
                Image(systemName: "photo.badge.checkmark")
                    .foregroundStyle(Theme.accent)
                Text("Limited photo access")
                    .font(Theme.TypeScale.headline)
                    .foregroundStyle(Theme.textPrimary)
            }
            Text("ReelMix can only use the photos you chose. Add more so it can find better shots.")
                .font(Theme.TypeScale.secondary)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Theme.Space.small) {
                SecondaryButton(title: "Choose more", systemImage: "photo.on.rectangle") {
                    model.openLimitedPicker()
                }
                SecondaryButton(title: "Full access", systemImage: "lock.open") {
                    model.openSettings()
                }
            }
        }
        .padding(Theme.Space.card)
        .glassPanel(cornerRadius: Theme.Radius.nested, shadow: false)
    }

    // MARK: - Hero

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.medium) {
            HStack(alignment: .top, spacing: Theme.Space.small) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Make a new reel")
                        .font(Theme.TypeScale.title2)
                        .foregroundStyle(Theme.textPrimary)
                    Text("Describe it in plain words. ReelMix picks the photos, adds motion and text, and renders a silent 9:16 video.")
                        .font(Theme.TypeScale.secondary)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.accentSoft))
                    .accessibilityHidden(true)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.tight) {
                    GlassChip(title: "2026 recap", systemImage: "calendar") { model.openMake(prefill: "2026 recap") }
                    GlassChip(title: "only landscapes", systemImage: "mountain.2.fill") { model.openMake(prefill: "only landscapes") }
                    GlassChip(title: "only food", systemImage: "fork.knife") { model.openMake(prefill: "only food") }
                }
            }
            PrimaryButton(title: "Make a reel", systemImage: "sparkles") {
                model.openMake()
            }
            HStack(spacing: 6) {
                Image(systemName: "iphone")
                Text("Runs on this iPhone · 1080×1920 · silent")
            }
            .font(Theme.TypeScale.caption)
            .foregroundStyle(Theme.textSecondary)
        }
        .padding(Theme.Space.large)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.card, tint: Theme.accent)
    }

    // MARK: - Scan banner

    private var scanBanner: some View {
        let total = model.assets.count
        let indexed = model.records.count
        let update = model.scanUpdate
        let scanning = model.isScanning
        let allReady = total > 0 && indexed >= total && model.lastScanDate != nil
        let fraction: Double = {
            guard let update, update.total > 0 else { return 0 }
            return min(1, max(0, Double(update.indexed) / Double(update.total)))
        }()
        return VStack(alignment: .leading, spacing: Theme.Space.tight) {
            HStack(spacing: Theme.Space.small) {
                ZStack {
                    Circle().fill(Theme.accentSoft).frame(width: 44, height: 44)
                    Image(systemName: scanning ? "photo.stack" : (allReady ? "checkmark.seal.fill" : "photo.stack"))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    if scanning {
                        Text("Scanning your library")
                            .font(Theme.TypeScale.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("\(update?.indexed ?? indexed) of \(update?.total ?? total) photos ready")
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(Theme.textSecondary)
                    } else if total == 0 {
                        Text("No photos in your library")
                            .font(Theme.TypeScale.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("Add photos to Photos, then scan again.")
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(Theme.textSecondary)
                    } else if allReady {
                        Text("\(indexed) photos ready")
                            .font(Theme.TypeScale.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("Last scan \(FormatText.day(model.lastScanDate ?? Date()))")
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        Text("Scan your library")
                            .font(Theme.TypeScale.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("\(indexed) of \(total) photos understood with Vision so far.")
                            .font(Theme.TypeScale.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer(minLength: 8)
                // Keep the chip clear of the floating + button on the smallest iPhone.
                if scanning {
                    GlassChip(title: "View") { model.showScan = true }
                        .padding(.trailing, 46)
                } else if total > 0 {
                    GlassChip(title: allReady ? "Scan again" : "Scan now") {
                        model.showScan = true
                        model.startScan()
                    }
                    .padding(.trailing, 46)
                }
            }
            if scanning && fraction > 0 {
                GlassProgressBar(value: fraction, height: 6)
            }
        }
        .padding(Theme.Space.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(cornerRadius: Theme.Radius.nested, shadow: false)
    }

    // MARK: - Gallery

    private var gallerySection: some View {
        VStack(alignment: .leading, spacing: Theme.Space.small) {
            HStack(alignment: .firstTextBaseline) {
                Text("Recent photos")
                    .font(Theme.TypeScale.section)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if !model.assets.isEmpty {
                    Text("\(model.assets.count) item\(model.assets.count == 1 ? "" : "s")")
                        .font(Theme.TypeScale.captionMedium)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            if model.assets.isEmpty {
                VStack(spacing: Theme.Space.small) {
                    EmptyStateView(symbol: "photo.on.rectangle",
                                   sentence: "No photos yet. Add a few photos to Photos and they will show up here.",
                                   buttonTitle: "Refresh") {
                        model.refreshLibrary()
                    }
                }
                .solidCard()
            } else {
                LazyVGrid(columns: columns, spacing: Theme.Layout.gallerySpacing) {
                    ForEach(model.assets, id: \.localIdentifier) { asset in
                        PhotoThumbnailView(asset: asset)
                    }
                }
            }
        }
    }

    private var floatingPlus: some View {
        HapticButton(action: { model.openMake() }) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .background(Circle().fill(Theme.accentGradient))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
                .shadow(color: Theme.accent.opacity(0.35), radius: 14, x: 0, y: 8)
        }
        .padding(.trailing, Theme.Space.screen)
        .padding(.bottom, Theme.Space.medium)
        .accessibilityLabel("Make a reel")
    }
}

struct PhotoThumbnailView: View {
    let asset: PHAsset
    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                } else {
                    SkeletonBlock(cornerRadius: 0)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if asset.mediaType == .video {
                    Image(systemName: "play.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .padding(6)
                }
            }
            .task(id: asset.localIdentifier) {
                image = nil
                image = await PhotoLibraryService.thumbnail(for: asset, pixelSize: CGSize(width: 420, height: 420))
            }
            .accessibilityLabel(asset.mediaType == .video ? "Video thumbnail" : "Photo thumbnail")
    }
}
