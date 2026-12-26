import Foundation
import UserNotifications

/// Alertes cœur, de jour et pendant le sommeil.
///
/// Honnêteté importante : la détection se fait à la réception des données
/// (ouverture de l'app ou réveil en arrière-plan par HealthKit), pas en
/// temps réel seconde par seconde, et ce n'est pas un diagnostic médical.
/// Le temps réel relève de l'Apple Watch elle-même.
@MainActor
final class AlertManager {
    private let defaults = UserDefaults.standard
    private let sentKey = "sentHeartAlerts"

    func requestNotificationAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func notificationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Vérifie le jour et la nuit les plus récents. Une seule alerte par
    /// mesure (anti-doublon persisté), pics d'effort ignorés : on ne regarde
    /// que la FC au repos, le minimum du jour et la moyenne de nuit.
    func check(nights: [Night], days: [Date: DayMetrics], settings: SettingsStore) {
        guard settings.alertsEnabled else { return }
        var sent = Set(defaults.stringArray(forKey: sentKey) ?? [])

        func fire(key: String, title: String, body: String) {
            guard !sent.contains(key) else { return }
            sent.insert(key)
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let request = UNNotificationRequest(identifier: key, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }

        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "yyyy-MM-dd"

        // Jour le plus récent avec mesures.
        if let latestDay = days.values.max(by: { $0.day < $1.day }) {
            let stamp = dayFormatter.string(from: latestDay.day)
            if let resting = latestDay.restingHR, resting >= settings.restingHighThreshold {
                fire(key: "resting-high-\(stamp)-\(Int(resting))",
                     title: "FC au repos élevée",
                     body: "\(Int(resting.rounded())) bpm au repos (seuil \(Int(settings.restingHighThreshold)) bpm). Si tu te sens mal, consulte un médecin.")
            }
            if let low = latestDay.hrMin, low <= settings.lowThreshold {
                fire(key: "hr-low-\(stamp)-\(Int(low))",
                     title: "Fréquence cardiaque basse",
                     body: "Minimum du jour à \(Int(low.rounded())) bpm (seuil \(Int(settings.lowThreshold)) bpm). Si tu te sens mal, consulte un médecin.")
            }
        }

        // Dernière nuit : moyenne de nuit et minimum de nuit.
        if let night = nights.last {
            let stamp = dayFormatter.string(from: night.day)
            if let average = night.hrAverage, average >= settings.nightAverageThreshold {
                fire(key: "night-avg-\(stamp)-\(Int(average))",
                     title: "Cœur rapide pendant la nuit",
                     body: "Moyenne de \(Int(average.rounded())) bpm pendant ton sommeil (seuil \(Int(settings.nightAverageThreshold)) bpm).")
            }
            if let low = night.hrMin, low <= settings.lowThreshold {
                fire(key: "night-low-\(stamp)-\(Int(low))",
                     title: "Fréquence basse pendant la nuit",
                     body: "Minimum de \(Int(low.rounded())) bpm pendant ton sommeil (seuil \(Int(settings.lowThreshold)) bpm).")
            }
            // Moyenne nettement au-dessus de l'habitude.
            let previousAverages = nights.dropLast().compactMap(\.hrAverage)
            if let average = night.hrAverage, previousAverages.count >= 3,
               let med = median(previousAverages), average > med + 10 {
                fire(key: "night-above-\(stamp)-\(Int(average))",
                     title: "Cœur de nuit au-dessus de ton habitude",
                     body: "\(Int(average.rounded())) bpm en moyenne contre \(Int(med.rounded())) bpm habituellement.")
            }
        }

        // Garde l'anti-doublon borné.
        defaults.set(Array(Array(sent).suffix(200)), forKey: sentKey)
    }
}
