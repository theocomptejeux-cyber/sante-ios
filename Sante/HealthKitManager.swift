import Foundation
import HealthKit
import WidgetKit

/// Lecture directe d'Apple Santé via HealthKit, sur l'iPhone uniquement.
/// Aucune donnée ne quitte l'appareil : pas de serveur, pas de compte.
@MainActor
final class HealthKitManager: ObservableObject {
    @Published private(set) var nights: [Night] = []          // nuits principales, triées
    @Published private(set) var days: [Date: DayMetrics] = [:]
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String? = nil
    @Published private(set) var authorizationRequested = false

    let store = HKHealthStore()
    private var observersStarted = false

    /// Types lus, en lecture seule. Pas d'activité, à la demande de Théo.
    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = []
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.insert(sleep) }
        // Température au poignet pendant le sommeil : iOS 17+, cible du projet.
        for id: HKQuantityTypeIdentifier in [.heartRate, .restingHeartRate,
                                             .heartRateVariabilitySDNN, .oxygenSaturation,
                                             .respiratoryRate, .appleSleepingWristTemperature] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { types.insert(t) }
        }
        return types
    }

    var isHealthDataAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// Déclenche la demande d'autorisation Apple Santé de l'app elle-même.
    /// Apple n'affiche la feuille qu'une fois ; ensuite, l'état se change
    /// dans Réglages › Santé › Accès aux données et appareils.
    func requestAuthorization() async {
        guard isHealthDataAvailable else {
            errorMessage = "Apple Santé n'est pas disponible sur cet appareil."
            return
        }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            authorizationRequested = true
            await load()
            startObservers()
        } catch {
            errorMessage = "Autorisation impossible : \(error.localizedDescription)"
        }
    }

    func load(historyDays: Int = 60) async {
        guard isHealthDataAvailable else { return }
        isLoading = true
        defer { isLoading = false }
        let cal = Calendar.current
        let end = Date()
        let start = cal.date(byAdding: .day, value: -historyDays, to: cal.startOfDay(for: end)) ?? end

        async let sleepSamples = fetchSleep(from: start, to: end)
        async let resting = dailyStats(.restingHeartRate, unit: .count().unitDivided(by: .minute()),
                                       options: .discreteAverage, from: start, to: end)
        async let hrv = dailyStats(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli),
                                   options: .discreteAverage, from: start, to: end)
        async let spo2 = dailyStats(.oxygenSaturation, unit: .percent(),
                                    options: .discreteAverage, from: start, to: end)
        async let resp = dailyStats(.respiratoryRate, unit: .count().unitDivided(by: .minute()),
                                    options: .discreteAverage, from: start, to: end)
        async let hrAvg = dailyStats(.heartRate, unit: .count().unitDivided(by: .minute()),
                                     options: .discreteAverage, from: start, to: end)
        async let hrMin = dailyStats(.heartRate, unit: .count().unitDivided(by: .minute()),
                                     options: .discreteMin, from: start, to: end)
        async let hrMax = dailyStats(.heartRate, unit: .count().unitDivided(by: .minute()),
                                     options: .discreteMax, from: start, to: end)
        async let wristTemp = dailyStats(.appleSleepingWristTemperature, unit: .degreeCelsius(),
                                         options: .discreteAverage, from: start, to: end)

        var builtNights = Self.buildNights(from: await sleepSamples)
        builtNights = await attachNightHeartRate(to: builtNights)

        var builtDays: [Date: DayMetrics] = [:]
        func merge(_ values: [Date: Double], _ apply: (inout DayMetrics, Double) -> Void) {
            for (day, value) in values {
                var metrics = builtDays[day] ?? DayMetrics(day: day)
                apply(&metrics, value)
                builtDays[day] = metrics
            }
        }
        merge(await resting) { $0.restingHR = $1 }
        merge(await hrv) { $0.hrv = $1 }
        merge(await spo2) { $0.spo2 = $1 }
        merge(await resp) { $0.respiratoryRate = $1 }
        merge(await hrAvg) { $0.hrAverage = $1 }
        merge(await hrMin) { $0.hrMin = $1 }
        merge(await hrMax) { $0.hrMax = $1 }
        merge(await wristTemp) { $0.wristTemp = $1 }

        nights = builtNights
        days = builtDays
        writeWidgetSnapshot()
    }

    func night(for day: Date) -> Night? {
        nights.first { Calendar.current.isDate($0.day, inSameDayAs: day) }
    }

    func metrics(for day: Date) -> DayMetrics? {
        days[Calendar.current.startOfDay(for: day)]
    }

    var lastDayWithData: Date? {
        let candidates = nights.map(\.day) + Array(days.keys)
        return candidates.max()
    }

    // MARK: - Requêtes HealthKit

    private func fetchSleep(from start: Date, to end: Date) async -> [HKCategorySample] {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate,
                                      limit: HKObjectQueryNoLimit,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, samples, _ in
                continuation.resume(returning: (samples as? [HKCategorySample]) ?? [])
            }
            store.execute(query)
        }
    }

    private func dailyStats(_ id: HKQuantityTypeIdentifier, unit: HKUnit,
                            options: HKStatisticsOptions,
                            from start: Date, to end: Date) async -> [Date: Double] {
        guard let type = HKObjectType.quantityType(forIdentifier: id) else { return [:] }
        let cal = Calendar.current
        let anchor = cal.startOfDay(for: start)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(quantityType: type,
                                                    quantitySamplePredicate: predicate,
                                                    options: options,
                                                    anchorDate: anchor,
                                                    intervalComponents: DateComponents(day: 1))
            query.initialResultsHandler = { _, collection, _ in
                var result: [Date: Double] = [:]
                collection?.enumerateStatistics(from: start, to: end) { stats, _ in
                    let quantity: HKQuantity?
                    switch options {
                    case .discreteMin: quantity = stats.minimumQuantity()
                    case .discreteMax: quantity = stats.maximumQuantity()
                    default: quantity = stats.averageQuantity()
                    }
                    if let quantity {
                        result[cal.startOfDay(for: stats.startDate)] = quantity.doubleValue(for: unit)
                    }
                }
                continuation.resume(returning: result)
            }
            store.execute(query)
        }
    }

    /// FC pendant chaque nuit : moyenne et plage, en excluant les 15 premières
    /// et dernières minutes (pics du coucher et du réveil).
    private func attachNightHeartRate(to nights: [Night]) async -> [Night] {
        guard let first = nights.first, let last = nights.last,
              let type = HKObjectType.quantityType(forIdentifier: .heartRate) else { return nights }
        let predicate = HKQuery.predicateForSamples(withStart: first.start, end: last.end, options: [])
        let unit = HKUnit.count().unitDivided(by: .minute())
        let samples: [(Date, Double)] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate,
                                      limit: HKObjectQueryNoLimit,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, samples, _ in
                let mapped = ((samples as? [HKQuantitySample]) ?? []).map {
                    ($0.startDate, $0.quantity.doubleValue(for: unit))
                }
                continuation.resume(returning: mapped)
            }
            store.execute(query)
        }
        return nights.map { night in
            let from = night.start.addingTimeInterval(15 * 60)
            let to = night.end.addingTimeInterval(-15 * 60)
            let values = samples.filter { $0.0 >= from && $0.0 <= to }.map(\.1)
            guard values.count >= 5 else { return night }
            var copy = night
            copy.hrAverage = values.reduce(0, +) / Double(values.count)
            copy.hrMin = values.min()
            copy.hrMax = values.max()
            return copy
        }
    }

    // MARK: - Construction des nuits

    /// Fusionne les segments en sessions (trous < 1 h), garde la plus longue
    /// session par jour de réveil comme nuit principale. Les siestes sont
    /// ainsi exclues des moyennes et des scores.
    nonisolated static func buildNights(from samples: [HKCategorySample]) -> [Night] {
        let asleepValues: Set<Int> = [
            HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
            HKCategoryValueSleepAnalysis.asleepCore.rawValue,
            HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
            HKCategoryValueSleepAnalysis.asleepREM.rawValue
        ]
        let relevant = samples
            .filter { asleepValues.contains($0.value) || $0.value == HKCategoryValueSleepAnalysis.awake.rawValue }
            .sorted { $0.startDate < $1.startDate }
        guard !relevant.isEmpty else { return [] }

        var sessions: [[HKCategorySample]] = []
        var current: [HKCategorySample] = [relevant[0]]
        var currentEnd = relevant[0].endDate
        for sample in relevant.dropFirst() {
            if sample.startDate.timeIntervalSince(currentEnd) < 3600 {
                current.append(sample)
                currentEnd = max(currentEnd, sample.endDate)
            } else {
                sessions.append(current)
                current = [sample]
                currentEnd = sample.endDate
            }
        }
        sessions.append(current)

        let cal = Calendar.current
        var bestByDay: [Date: Night] = [:]
        for session in sessions {
            guard let start = session.map(\.startDate).min(),
                  let end = session.map(\.endDate).max() else { continue }
            var deep: TimeInterval = 0, rem: TimeInterval = 0
            var core: TimeInterval = 0, awake: TimeInterval = 0
            var awakenings = 0
            var previousWasAwake = false
            for sample in session {
                let duration = sample.endDate.timeIntervalSince(sample.startDate)
                switch sample.value {
                case HKCategoryValueSleepAnalysis.asleepDeep.rawValue: deep += duration
                case HKCategoryValueSleepAnalysis.asleepREM.rawValue: rem += duration
                case HKCategoryValueSleepAnalysis.awake.rawValue:
                    awake += duration
                    if !previousWasAwake { awakenings += 1 }
                    previousWasAwake = true
                default: core += duration
                }
                if sample.value != HKCategoryValueSleepAnalysis.awake.rawValue {
                    previousWasAwake = false
                }
            }
            let night = Night(day: cal.startOfDay(for: end), start: start, end: end,
                              deep: deep, rem: rem, core: core, awake: awake,
                              awakenings: awakenings)
            guard night.asleep >= 3600 else { continue } // ignore les micro-sessions
            if let existing = bestByDay[night.day], existing.asleep >= night.asleep {
                continue
            }
            bestByDay[night.day] = night
        }
        return bestByDay.values.sorted { $0.day < $1.day }
    }

    // MARK: - Veille en arrière-plan (alertes à la réception des données)

    /// Réveille l'app quand de nouvelles données sommeil/cœur arrivent,
    /// pour vérifier les alertes. Ce n'est pas du temps réel.
    func startObservers(onUpdate: @escaping () -> Void = {}) {
        guard !observersStarted, isHealthDataAvailable else { return }
        observersStarted = true
        var types: [HKSampleType] = []
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.append(sleep) }
        if let resting = HKObjectType.quantityType(forIdentifier: .restingHeartRate) { types.append(resting) }
        if let hr = HKObjectType.quantityType(forIdentifier: .heartRate) { types.append(hr) }
        for type in types {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completion, _ in
                Task { @MainActor in
                    await self?.load()
                    onUpdate()
                    completion()
                }
            }
            store.execute(query)
            store.enableBackgroundDelivery(for: type, frequency: .hourly) { _, _ in }
        }
    }

    // MARK: - Widget

    /// Le widget lit un résumé écrit par l'app dans l'App Group partagé.
    /// Scores en Int, -1 = absent (jamais un zéro inventé) ; dates en
    /// timestamps Unix. Les anciennes clés sont conservées pour
    /// compatibilité avec le widget déjà installé.
    private func writeWidgetSnapshot() {
        guard let defaults = UserDefaults(suiteName: "group.com.theo.sante"),
              let night = nights.last else { return }
        let scores = ScoreEngine.scores(for: night.day, nights: nights, days: days)
        let metrics = days[night.day]
        // Seuils d'alerte réglés par Théo, lus dans les mêmes clés
        // UserDefaults que SettingsStore (défauts 80 / 40 bpm).
        let nightAverageThreshold = UserDefaults.standard.object(forKey: "nightAverage") as? Double ?? 80
        let lowThreshold = UserDefaults.standard.object(forKey: "lowThreshold") as? Double ?? 40
        let heartAnomaly = (night.hrAverage.map { $0 >= nightAverageThreshold } ?? false)
            || (night.hrMin.map { $0 <= lowThreshold } ?? false)
        let snapshot: [String: Any] = [
            // Anciennes clés, conservées.
            "day": night.day.timeIntervalSince1970,
            "duration": night.asleep,
            "efficiency": night.efficiency,
            "hrAverage": night.hrAverage ?? -1,
            // Scores du jour de la dernière nuit.
            "energy": scores.energy?.value ?? -1,
            "recovery": scores.recovery?.value ?? -1,
            "sleepScore": scores.sleep?.value ?? -1,
            "stress": scores.stress?.value ?? -1,
            // Dernière nuit et cœur associé.
            "nightDurationSec": night.asleep,
            "nightStart": night.start.timeIntervalSince1970,
            "nightEnd": night.end.timeIntervalSince1970,
            "sleepHR": night.hrAverage ?? -1,
            "sleepHRMin": night.hrMin ?? -1,
            "restingHR": metrics?.restingHR ?? -1,
            "hrv": metrics?.hrv ?? -1,
            "dataDay": night.day.timeIntervalSince1970,
            "heartAnomaly": heartAnomaly
        ]
        defaults.set(snapshot, forKey: "lastNightSnapshot")
        WidgetCenter.shared.reloadAllTimelines()
    }
}
