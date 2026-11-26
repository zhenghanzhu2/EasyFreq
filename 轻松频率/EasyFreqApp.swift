import SwiftUI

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

    init() {
        #if DEBUG
        AudioFormatSelfTest.runIfRequested()
        #endif
        let player = CalmPlayer()
        let petStore = PetStore()
        _player = StateObject(wrappedValue: player)
        _petStore = StateObject(wrappedValue: petStore)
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
        // Keep the intent alive through a cold audio load and ActivityKit's background request.
        let finishWidgetAction: @MainActor () async -> Void = {
            await player.waitForTrackLoad()
            let manager = LiveActivityManager.shared
            manager.synchronize(with: player, petStore: petStore)
            await manager.updateTask?.value
            CompanionWidgetPublisher.publish(player: player, petStore: petStore)
        }
        CompanionWidgetIntentRouter.onTogglePlayback = {
            player.playPause()
            await finishWidgetAction()
        }
        CompanionWidgetIntentRouter.onTogglePurr = { wakeIfIdle in
            player.togglePurrLayer()
            if wakeIfIdle && !player.isPlaying && player.purrLayerVolume > 0.01 { player.playPause() }
            await finishWidgetAction()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(player: player, petStore: petStore)
                .environmentObject(player)
                .environmentObject(weather)
                .environmentObject(petStore)
                .environment(\.appTheme, appTheme)
                .preferredColorScheme(appTheme.colorScheme)
                .onAppear {
                    petStore.applyNeglectIfNeeded()
                    LiveActivityManager.shared.synchronize(with: player, petStore: petStore)
                    CompanionWidgetPublisher.publish(player: player, petStore: petStore)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { LiveActivityManager.shared.synchronize(with: player, petStore: petStore) }
                    if phase == .background {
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
}
