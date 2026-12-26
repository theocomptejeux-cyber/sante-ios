import SwiftUI

@main
struct SanteApp: App {
    @StateObject private var health = HealthKitManager()
    @StateObject private var settings = SettingsStore()
    private let alerts = AlertManager()

    var body: some Scene {
        WindowGroup {
            ContentView(alerts: alerts)
                .environmentObject(health)
                .environmentObject(settings)
                .preferredColorScheme(.dark)
        }
    }
}
