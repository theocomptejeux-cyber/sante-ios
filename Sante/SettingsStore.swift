import Foundation

/// Réglages persistés sur l'iPhone uniquement (UserDefaults).
final class SettingsStore: ObservableObject {
    @Published var alertsEnabled: Bool { didSet { defaults.set(alertsEnabled, forKey: "alertsEnabled") } }
    @Published var restingHighThreshold: Double { didSet { defaults.set(restingHighThreshold, forKey: "restingHigh") } }
    @Published var lowThreshold: Double { didSet { defaults.set(lowThreshold, forKey: "lowThreshold") } }
    @Published var nightAverageThreshold: Double { didSet { defaults.set(nightAverageThreshold, forKey: "nightAverage") } }
    /// Décalage du coucher visé par rapport au coucher médian, en minutes.
    @Published var bedtimeOffsetMinutes: Int { didSet { defaults.set(bedtimeOffsetMinutes, forKey: "bedtimeOffset") } }
    @Published var hasAskedHealthKit: Bool { didSet { defaults.set(hasAskedHealthKit, forKey: "hasAskedHealthKit") } }
    /// Étapes du plan du soir cochées, par jour (clé = jour ISO).
    @Published var eveningPlanDone: [String: [String]] {
        didSet { defaults.set(eveningPlanDone, forKey: "eveningPlanDone") }
    }

    private let defaults = UserDefaults.standard

    init() {
        alertsEnabled = defaults.object(forKey: "alertsEnabled") as? Bool ?? true
        restingHighThreshold = defaults.object(forKey: "restingHigh") as? Double ?? 100
        lowThreshold = defaults.object(forKey: "lowThreshold") as? Double ?? 40
        nightAverageThreshold = defaults.object(forKey: "nightAverage") as? Double ?? 80
        bedtimeOffsetMinutes = defaults.object(forKey: "bedtimeOffset") as? Int ?? -15
        hasAskedHealthKit = defaults.bool(forKey: "hasAskedHealthKit")
        eveningPlanDone = defaults.dictionary(forKey: "eveningPlanDone") as? [String: [String]] ?? [:]
    }
}
