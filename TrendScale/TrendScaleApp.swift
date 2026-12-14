import SwiftUI
import SwiftData
import UIKit

@main
struct TrendScaleApp: App {
    static private(set) var isCloudKitConfigured: Bool = false

    static var cloudKitStatusDetail: String {
        if isCloudKitConfigured && FileManager.default.ubiquityIdentityToken != nil {
            return "iCloud Private Sync (Automatic)"
        }
        return "Local on-device storage"
    }

    let modelContainer: ModelContainer
    @AppStorage("appThemeMode") private var appThemeModeRaw: String = AppThemeMode.system.rawValue

    private var themeMode: AppThemeMode {
        AppThemeMode(rawValue: appThemeModeRaw) ?? .system
    }

    init() {
        Self.configureAdaptiveAppearance()
        NotificationManager.shared.configureDelegate()

        let schema = Schema([
            UserProfile.self,
            WeightEntry.self
        ])

        // Only enable CloudKit-backed ModelConfiguration when an active iCloud account token exists.
        // Using a stable store name ("TrendScaleStore") prevents accidental store resets across builds.
        let hasICloudToken = FileManager.default.ubiquityIdentityToken != nil

        if hasICloudToken {
            let cloudConfig = ModelConfiguration(
                "TrendScaleStore",
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .automatic
            )
            if let cloudContainer = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
                self.modelContainer = cloudContainer
                Self.isCloudKitConfigured = true
                return
            }
        }

        // Reliable local SQLite store fallback when iCloud is unavailable or unprovisioned
        let localConfig = ModelConfiguration(
            "TrendScaleStore",
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .none
        )
        do {
            self.modelContainer = try ModelContainer(for: schema, configurations: [localConfig])
            Self.isCloudKitConfigured = false
        } catch {
            fatalError("Failed to initialize TrendScale SwiftData container: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(themeMode.colorScheme)
                .task {
                    // Publish as soon as the container is loaded, independent of any view @Query timing.
                    WidgetSnapshotSync.updateSnapshot(context: modelContainer.mainContext)
                }
        }
        .modelContainer(modelContainer)
    }

    private static func configureAdaptiveAppearance() {
        let dynamicBackground = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.black
                : UIColor(red: 0.949, green: 0.949, blue: 0.969, alpha: 1.0)
        }
        let dynamicShadow = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.08)
                : UIColor.black.withAlphaComponent(0.08)
        }
        let dynamicTitleColor = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white
                : UIColor(red: 0.067, green: 0.094, blue: 0.153, alpha: 1.0)
        }

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = dynamicBackground
        tabAppearance.shadowColor = dynamicShadow
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = dynamicBackground
        navAppearance.shadowColor = UIColor.clear
        navAppearance.titleTextAttributes = [.foregroundColor: dynamicTitleColor]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: dynamicTitleColor]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
    }
}
