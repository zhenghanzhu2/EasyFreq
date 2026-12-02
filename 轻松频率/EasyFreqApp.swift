import AppIntents
import SwiftUI
import UIKit

@MainActor
final class AppSessionContainer {
    static let shared = AppSessionContainer()

    let player: CalmPlayer
    let petStore: PetStore
    let widgetBridge: CompanionWidgetActionBridge

    private init() {
        let player = CalmPlayer()
        let petStore = PetStore()
        self.player = player
        self.petStore = petStore

        IntentPlaybackController.register(player)
        player.petEarningsHook = { [weak player, weak petStore] in
            guard let player, let petStore else { return }
            petStore.syncListeningEarnings(history: player.listeningHistory, currentSceneName: player.activeScene.name)
        }
        player.petEarningsHook?()
        player.periodicSyncHook = { [weak player, weak petStore] in
            guard let player, let petStore else { return }
            LiveActivityManager.shared.synchronize(with: player, petStore: petStore)
            CompanionWidgetPublisher.publish(player: player, petStore: petStore)
        }
        // Keep the intent alive through cold audio loads and ActivityKit's background request.
        let finishWidgetAction: @MainActor @Sendable () async -> Void = {
            await player.waitForPendingPlaybackLoads()
            let manager = LiveActivityManager.shared
            manager.synchronize(with: player, petStore: petStore)
            await manager.updateTask?.value
            CompanionWidgetPublisher.publish(player: player, petStore: petStore)
        }
        let togglePlayback: @MainActor @Sendable () async -> Void = {
            player.playPause()
            await finishWidgetAction()
        }
        let togglePurr: @MainActor @Sendable (Bool) async -> Void = { wakeIfIdle in
            player.togglePurrFromWidget(wakeIfIdle: wakeIfIdle)
            await finishWidgetAction()
        }
        self.widgetBridge = CompanionWidgetActionBridge(
            togglePlayback: togglePlayback,
            togglePurr: togglePurr
        )
        CompanionWidgetIntentRouter.onTogglePlayback = togglePlayback
        CompanionWidgetIntentRouter.onTogglePurr = togglePurr
    }
}

private struct WindowAppearanceSync: UIViewRepresentable {
    final class MarkerView: UIView {
        var targetStyle: UIUserInterfaceStyle = .unspecified

        override func didMoveToWindow() {
            super.didMoveToWindow()
            applyStyle()
        }

        func applyStyle() {
            window?.overrideUserInterfaceStyle = targetStyle
            for scene in UIApplication.shared.connectedScenes {
                guard let windowScene = scene as? UIWindowScene else { continue }
                for window in windowScene.windows {
                    if window.overrideUserInterfaceStyle != targetStyle {
                        window.overrideUserInterfaceStyle = targetStyle
                    }
                }
            }
        }
    }

    let style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> MarkerView {
        let view = MarkerView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.targetStyle = style
        return view
    }

    func updateUIView(_ uiView: MarkerView, context: Context) {
        uiView.targetStyle = style
        uiView.applyStyle()
    }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case light
    case system
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: "白天"
        case .system: "跟随系统"
        case .dark: "夜间"
        }
    }

    var icon: String {
        switch self {
        case .light: "sun.max.fill"
        case .system: "circle.lefthalf.filled"
        case .dark: "moon.fill"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .light: .light
        case .system: nil
        case .dark: .dark
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .light: .light
        case .system: .unspecified
        case .dark: .dark
        }
    }

    func usesNightLighting(colorScheme: ColorScheme, localTimeIsNight: Bool) -> Bool {
        switch self {
        case .light: false
        case .dark: true
        case .system: colorScheme == .dark || localTimeIsNight
        }
    }
}

extension EnvironmentValues {
    @Entry var appTheme: AppTheme = .dark
}

@main
struct EasyFreqApp: App {
    @StateObject private var player: CalmPlayer
    @StateObject private var petStore: PetStore
    @StateObject private var weather = WeatherService()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("quietflow.fadeOut") private var fadesOut = true
    @AppStorage("quietflow.appearance") private var appTheme: AppTheme = .dark
    @State private var wasBackgrounded = false

    init() {
        #if DEBUG
        AudioFormatSelfTest.runIfRequested()
        #endif
        let container = AppSessionContainer.shared
        AppDependencyManager.shared.add(dependency: container.widgetBridge)
        _player = StateObject(wrappedValue: container.player)
        _petStore = StateObject(wrappedValue: container.petStore)
    }

    var body: some Scene {
        WindowGroup {
            RootView(player: player, petStore: petStore)
                .environmentObject(player)
                .environmentObject(weather)
                .environmentObject(petStore)
                .environment(\.appTheme, appTheme)
                .background(
                    WindowAppearanceSync(style: appTheme.interfaceStyle)
                        .frame(width: 0, height: 0)
                )
                .onAppear {
                    applyWindowAppearance(appTheme)
                    LiveActivityManager.shared.synchronize(with: player, petStore: petStore)
                    CompanionWidgetPublisher.publish(player: player, petStore: petStore)
                }
                .onChange(of: appTheme, initial: true) { _, newTheme in
                    applyWindowAppearance(newTheme)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        applyWindowAppearance(appTheme)
                        if wasBackgrounded {
                            wasBackgrounded = false
                            petStore.applyNeglectIfNeeded()
                        }
                        LiveActivityManager.shared.synchronize(with: player, petStore: petStore)
                    }
                    if phase == .background {
                        wasBackgrounded = true
                        ArtworkImageCache.clear()
                        BossScenePainter.clearCache()
                        player.flushProgressForBackground()
                        CompanionWidgetPublisher.publish(player: player, petStore: petStore)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    ArtworkImageCache.clear()
                    BossScenePainter.clearCache()
                }
                .onChange(of: fadesOut) { syncSystemViews() }
                .onChange(of: player.isPlaying) { syncSystemViews() }
                .onChange(of: player.activeScene) { syncSystemViews() }
                .onChange(of: player.currentTrack.id) { syncSystemViews() }
                .onChange(of: player.purrLayerVolume > 0.01) { syncSystemViews() }
                .onChange(of: player.selectedMinutes) { syncSystemViews() }
                .onChange(of: petStore.profile.name) { syncSystemViews() }
                .onChange(of: petStore.equippedSkins) { syncSystemViews() }
                .onChange(of: petStore.unlockedSkins) { syncSystemViews() }
        }
    }

    private func syncSystemViews() {
        LiveActivityManager.shared.synchronize(with: player, petStore: petStore)
        CompanionWidgetPublisher.publish(player: player, petStore: petStore)
    }

    private func applyWindowAppearance(_ theme: AppTheme) {
        let style = theme.interfaceStyle
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}
