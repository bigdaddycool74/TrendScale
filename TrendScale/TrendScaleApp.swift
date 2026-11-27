import SwiftUI
import SwiftData
import UIKit

@main
struct TrendScaleApp: App {
    static private(set) var isCloudKitActive: Bool = false

    let modelContainer: ModelContainer

    init() {
        Self.configureAmoledAppearance()

        let schema = Schema([
            UserProfile.self,
            WeightEntry.self
        ])

        // Phase 2 iCloud Sync: SwiftData + CloudKit automatic private database
        // backed by iCloud.com.bigdaddycool74.TrendScale in TrendScale.entitlements.
        let cloudConfig = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .automatic
        )

        if let cloudContainer = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
            self.modelContainer = cloudContainer
            Self.isCloudKitActive = true
        } else {
            // Graceful local fallback for unsigned/sideloaded builds without iCloud provisioning
            let localConfig = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .none
            )
            do {
                self.modelContainer = try ModelContainer(for: schema, configurations: [localConfig])
                Self.isCloudKitActive = false
            } catch {
                fatalError("Failed to initialize TrendScale SwiftData container: \(error)")
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
        .modelContainer(modelContainer)
    }

    private static func configureAmoledAppearance() {
        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = UIColor.black
        tabAppearance.shadowColor = UIColor.white.withAlphaComponent(0.08)
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        navAppearance.backgroundColor = UIColor.black
        navAppearance.shadowColor = UIColor.clear
        navAppearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
    }
}
