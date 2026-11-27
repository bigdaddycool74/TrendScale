import SwiftUI
import SwiftData
import CloudKit
import UIKit

@main
struct TrendScaleApp: App {
    static private(set) var isCloudKitConfigured: Bool = false

    let modelContainer: ModelContainer

    init() {
        Self.configureAmoledAppearance()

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

    /// Asynchronously verifies whether the CloudKit container is actually reachable and signed in.
    static func checkRealCloudKitStatus() async -> (isActive: Bool, detail: String) {
        guard isCloudKitConfigured else {
            return (false, "Local device storage (iCloud unavailable)")
        }
        guard FileManager.default.ubiquityIdentityToken != nil else {
            return (false, "Sign in to iCloud in iOS Settings")
        }
        do {
            let status = try await CKContainer(identifier: "iCloud.com.bigdaddycool74.TrendScale").accountStatus()
            switch status {
            case .available:
                return (true, "iCloud.com.bigdaddycool74.TrendScale")
            case .noAccount:
                return (false, "No iCloud account signed in")
            case .restricted:
                return (false, "iCloud access restricted")
            case .temporarilyUnavailable:
                return (false, "iCloud temporarily unavailable")
            case .couldNotDetermine:
                return (false, "Local storage (iCloud status undetermined)")
            @unknown default:
                return (false, "Local storage active")
            }
        } catch {
            return (false, "Local storage (CloudKit not provisioned)")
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
