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
}

@main
struct EasyFreqApp: App {
    @StateObject private var player = CalmPlayer()
    @StateObject private var petStore = PetStore()
    @AppStorage("quietflow.appearance") private var appTheme: AppTheme = .dark

    init() {
        #if DEBUG
        AudioFormatSelfTest.runIfRequested()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(player)
                .environmentObject(petStore)
                .preferredColorScheme(appTheme.colorScheme)
                .onAppear {
                    // 播放器的 tick 直连养成系统，产出不依赖 SwiftUI onReceive
                    player.petEarningsHook = { [petStore] in
                        petStore.syncListeningEarnings(history: player.listeningHistory)
                    }
                    petStore.applyNeglectIfNeeded()
                }
        }
    }
}
