import Foundation

/// Calcul des scores, identique partout dans l'app et le widget.
/// Le score de nuit est calculé ici, sur l'entièreté de la nuit principale.
///
/// Règles de fiabilité (demande centrale de Théo) :
/// - chaque score est comparé aux nuits/jours *précédents* uniquement,
///   jamais au jour lui-même ; la référence est une médiane pondérée par
///   récence (demi-vie 14 jours : une nuit d'il y a 2 semaines pèse moitié
///   moins qu'hier), valeurs aberrantes écartées prudemment (au-delà de
///   3,5 écarts absolus médians, seulement s'il reste ≥ 3 références) ;
/// - minimum 3 références pour chaque comparaison, sinon pas de score
///   (ou composante `nil`) et l'app explique pourquoi ;
/// - aucune norme générique (pas de « 8 h pour tout le monde ») : la
///   référence, c'est l'habitude de Théo. Une nuit exactement dans
///   l'habitude vaut environ 75 par composante, pas 95 ;
/// - les écarts sont adoucis tant que l'historique est court
///   (`softening` : 0,72 à 3 nuits de référence, plein effet à 15) ;
/// - chaque score porte sa fiabilité propre et une fourchette d'autant
///   plus large que l'historique est court ou qu'il manque des signaux.
///
/// Score de nuit : 6 composantes pondérées — durée 34 %, continuité 20 %,
/// phases 18 %, cœur de nuit 14 %, signaux du corps 7 %, régularité 7 %.
/// Une composante sans données est `nil` : son poids est redistribué sur
/// les autres, mais le total est ramené vers le neutre (62) à hauteur de
/// la moitié du poids manquant, et la fiabilité baisse. Plafonds si un
/// pilier est faible : durée < 65 % de l'habitude → total ≤ 55 ;
/// < 80 % → ≤ 68 ; nuit < 4 h → ≤ 45, < 5 h → ≤ 58 ; composante < 20
/// → ≤ 62. Une très courte nuit ne peut donc pas afficher un beau score
/// grâce aux autres composantes.
enum ScoreEngine {

    // MARK: - Scores d'un jour

    static func scores(for day: Date, nights: [Night], days: [Date: DayMetrics]) -> Scores {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: day)
        let night = nights.first { cal.isDate($0.day, inSameDayAs: dayStart) }
        let metrics = days[dayStart]
        let refNights = nights.filter { $0.day < dayStart }.sorted { $0.day < $1.day }
        let refDays = days.values.filter { $0.day < dayStart }.sorted { $0.day < $1.day }

        var result = Scores()
        result.referenceNights = refNights.count
        result.referenceDays = refDays.count
        result.sleepDebt = sleepDebt(upTo: dayStart, nights: nights)

        guard let night else {
            result.missingReason = "Pas de nuit enregistrée ce jour-là : aucun score calculé."
            return result
        }
        guard refNights.count >= 3 else {
            result.missingReason = "Il faut au moins 3 nuits précédentes pour calculer des scores fiables (\(refNights.count) pour l'instant). Ils apparaîtront tout seuls."
            return result
        }

        let soft = softening(referenceCount: refNights.count)

        // --- Composante durée (34 %) : durée vs habitude.
        // 75 dans l'habitude, ±16 points par tranche de 10 % d'écart.
        guard let durationRef = reference(refNights.map { (day: $0.day, value: $0.asleep) },
                                          before: dayStart) else {
            result.missingReason = "Pas assez de nuits de référence pour calculer des scores fiables."
            return result
        }
        let durationRatio = durationRef.median > 0 ? night.asleep / durationRef.median : 1
        let durationScore = clampD(75 + (durationRatio - 1) * 160 * soft, 5, 98)
        result.factors.append("Nuit de \(Fmt.duration(night.asleep)) contre \(Fmt.duration(durationRef.median)) habituellement (\(Fmt.signedDuration(night.asleep - durationRef.median))).")

        // --- Composante phases (18 %) : part profond + paradoxal vs habitude.
        // Sans phases mesurées (ni cette nuit, ni en référence) : nil.
        var phasesScore: Double? = nil
        var phasesDetail = "Phases non détaillées cette nuit (profond et paradoxal non mesurés)."
        if night.asleep > 0, night.deep + night.rem > 0 {
            let share = (night.deep + night.rem) / night.asleep
            let refShares = refNights.filter { $0.asleep > 0 && $0.deep + $0.rem > 0 }
                .map { (day: $0.day, value: ($0.deep + $0.rem) / $0.asleep) }
            if let shareRef = reference(refShares, before: dayStart) {
                phasesScore = clampD(75 + (share - shareRef.median) * 220 * soft, 10, 97)
                phasesDetail = "Profond + paradoxal \(Fmt.percent(share)) de la nuit, contre \(Fmt.percent(shareRef.median)) habituellement."
            } else {
                phasesDetail = "Pas assez de nuits avec phases mesurées pour comparer (3 minimum)."
            }
        }

        // --- Composante continuité (20 %) : efficacité et réveils vs habitude.
        var continuityScore: Double? = nil
        var continuityDetail = "Continuité non calculable."
        if let effRef = reference(refNights.map { (day: $0.day, value: $0.efficiency) }, before: dayStart),
           let awakRef = reference(refNights.map { (day: $0.day, value: Double($0.awakenings)) }, before: dayStart) {
            continuityScore = clampD(75 + (night.efficiency - effRef.median) * 260 * soft
                                     + (awakRef.median - Double(night.awakenings)) * 2.5, 5, 97)
            continuityDetail = "Efficacité \(Fmt.percent(night.efficiency)) (habitude \(Fmt.percent(effRef.median))), \(night.awakenings) réveil(s)."
            result.factors.append(continuityDetail)
        }

        // --- Composante cœur de nuit (14 %) : FC moyenne de la nuit vs
        // habitude. Plus bas que d'habitude = mieux, borné pour ne jamais
        // récompenser une valeur extrême.
        var nightHeartScore: Double? = nil
        var nightHeartDetail = "FC de nuit non mesurée cette nuit."
        var nightHRDelta: Double? = nil
        var nightHRRefCount = 0
        if let hrAverage = night.hrAverage {
            let refHR = refNights.compactMap { n in n.hrAverage.map { (day: n.day, value: $0) } }
            if let hrRef = reference(refHR, before: dayStart) {
                let delta = clampD(hrAverage - hrRef.median, -25, 30)
                nightHRDelta = delta
                nightHRRefCount = hrRef.count
                nightHeartScore = clampD(75 - delta * 3 * soft, 10, 97)
                nightHeartDetail = "FC moyenne de nuit \(Fmt.bpm(hrAverage)), contre \(Fmt.bpm(hrRef.median)) habituellement (\(Fmt.signedInt(delta)) bpm)."
                result.factors.append(nightHeartDetail)
            } else {
                nightHeartDetail = "Pas assez de nuits avec FC mesurée pour comparer (3 minimum)."
            }
        }

        // --- Composante signaux du corps (7 %) : SpO2, respiration et
        // température au poignet du jour du réveil, chacun vs son habitude.
        // Moyenne des sous-signaux disponibles ; aucun → nil.
        var bodyScore: Double? = nil
        var bodyDetail = "SpO2, respiration et température au poignet non mesurées ou sans référence."
        var bodyParts: [(score: Double, text: String)] = []
        if let spo2 = metrics?.spo2,
           let ref = reference(refDays.compactMap { m in m.spo2.map { (day: m.day, value: $0) } }, before: dayStart) {
            var s = clampD(78 + (spo2 - ref.median) * 400, 5, 95)
            if spo2 < 0.90 { s = min(s, 40) } // garde-fou : SpO2 basse jamais anodine
            bodyParts.append((s, "SpO2 \(Fmt.percent(spo2))"))
        }
        if let resp = metrics?.respiratoryRate,
           let ref = reference(refDays.compactMap { m in m.respiratoryRate.map { (day: m.day, value: $0) } }, before: dayStart) {
            let s = clampD(78 - abs(resp - ref.median) * 6, 5, 95)
            bodyParts.append((s, "respiration \(String(format: "%.0f", resp))/min"))
        }
        if let temp = metrics?.wristTemp,
           let ref = reference(refDays.compactMap { m in m.wristTemp.map { (day: m.day, value: $0) } }, before: dayStart) {
            let s = clampD(78 - abs(temp - ref.median) * 35, 5, 95)
            let text = String(format: "%.1f", temp).replacingOccurrences(of: ".", with: ",")
            bodyParts.append((s, "température au poignet \(text) °C"))
        }
        if !bodyParts.isEmpty {
            bodyScore = bodyParts.map(\.score).reduce(0, +) / Double(bodyParts.count)
            bodyDetail = bodyParts.map(\.text).joined(separator: " · ") + " (vs habitude)."
        }

        // --- Composante régularité (7 %) : milieu de nuit vs habitude,
        // écart circulaire (23 h 50 vs 0 h 10 = 20 min, pas 23 h 40).
        // La référence est une moyenne circulaire pondérée par récence,
        // milieux aberrants (> 3 h de la moyenne) écartés si possible.
        let midpoint = midpointMinutes(night)
        var refMidpoints = refNights.map {
            (minutes: midpointMinutes($0), weight: recencyWeight(day: $0.day, before: dayStart))
        }
        var habitualMidpoint = circularMeanMinutes(refMidpoints)
        if refMidpoints.count >= 5 {
            let kept = refMidpoints.filter { circularDistanceMinutes($0.minutes, habitualMidpoint) <= 180 }
            if kept.count >= 3 {
                refMidpoints = kept
                habitualMidpoint = circularMeanMinutes(refMidpoints)
            }
        }
        let midpointDeviation = circularDistanceMinutes(midpoint, habitualMidpoint)
        let regularityScore = clampD(82 - midpointDeviation * 0.45 * (0.6 + 0.4 * soft), 15, 95)
        let midpointDate = night.start.addingTimeInterval(night.span / 2)
        let regularityDetail = "Milieu de nuit à \(Fmt.time(midpointDate)), écart de \(Int(midpointDeviation.rounded())) min vs habitude."

        // --- Total de nuit : moyenne pondérée des composantes disponibles,
        // ramenée vers le neutre selon le poids manquant, puis plafonds.
        let rawComponents: [(name: String, score: Double?, weight: Double, detail: String)] = [
            ("Durée", durationScore, 0.34,
             "\(Fmt.duration(night.asleep)) contre \(Fmt.duration(durationRef.median)) habituellement."),
            ("Continuité", continuityScore, 0.20, continuityDetail),
            ("Phases", phasesScore, 0.18, phasesDetail),
            ("Cœur de nuit", nightHeartScore, 0.14, nightHeartDetail),
            ("Signaux du corps", bodyScore, 0.07, bodyDetail),
            ("Régularité", regularityScore, 0.07, regularityDetail)
        ]
        result.components = rawComponents.map {
            NightComponent(name: $0.name,
                           score: $0.score.map { Int($0.rounded()) },
                           weight: $0.weight,
                           detail: $0.detail)
        }
        let available = rawComponents.compactMap { c in c.score.map { (score: $0, weight: c.weight) } }
        let availableWeight = available.map(\.weight).reduce(0, +)
        let missingWeight = max(0, 1 - availableWeight)
        let weightedMean = availableWeight > 0
            ? available.map { $0.score * $0.weight }.reduce(0, +) / availableWeight
            : 62
        var sleepRaw = weightedMean * (1 - 0.5 * missingWeight) + 62 * (0.5 * missingWeight)
        var capped = false
        if durationRatio < 0.65, sleepRaw > 55 { sleepRaw = 55; capped = true }
        else if durationRatio < 0.80, sleepRaw > 68 { sleepRaw = 68; capped = true }
        if night.asleep < 4 * 3600, sleepRaw > 45 { sleepRaw = 45; capped = true }
        else if night.asleep < 5 * 3600, sleepRaw > 58 { sleepRaw = 58; capped = true }
        if let weakest = available.map(\.score).min(), weakest < 20, sleepRaw > 62 {
            sleepRaw = 62; capped = true
        }
        if capped {
            result.factors.append("Score de nuit plafonné : un pilier de la nuit est faible, les autres composantes ne compensent pas tout.")
        }
        let sleepDowngrades = (missingWeight >= 0.15 ? 1 : 0) + (missingWeight >= 0.35 ? 1 : 0)
        let sleepReliability = downgraded(baseReliability(referenceCount: durationRef.count),
                                          by: sleepDowngrades)
        let sleep = makeScore(sleepRaw, reliability: sleepReliability,
                              extraHalfWidth: min(6, Int((missingWeight * 20).rounded())))
        result.sleep = sleep

        // --- Signaux du cœur de jour, alignés sur le jour du réveil.
        var hrvDeltaPercent: Double? = nil
        var hrvRefCount = 0
        if let hrv = metrics?.hrv,
           let ref = reference(refDays.compactMap { m in m.hrv.map { (day: m.day, value: $0) } }, before: dayStart),
           ref.median > 0 {
            hrvDeltaPercent = clampD((hrv - ref.median) / ref.median * 100, -70, 120)
            hrvRefCount = ref.count
            result.factors.append("Variabilité \(String(format: "%.0f", hrv)) ms (\(Fmt.signedInt(hrvDeltaPercent!)) % vs habitude).")
        }
        var restingDelta: Double? = nil
        var restingRefCount = 0
        if let resting = metrics?.restingHR,
           let ref = reference(refDays.compactMap { m in m.restingHR.map { (day: m.day, value: $0) } }, before: dayStart) {
            restingDelta = clampD(resting - ref.median, -20, 25)
            restingRefCount = ref.count
            result.factors.append("FC au repos \(Fmt.bpm(resting)) (\(Fmt.signedInt(restingDelta!)) bpm vs habitude).")
        }

        // --- Récupération : seulement si une mesure du cœur du jour du
        // réveil est alignée sur la nuit et comparable à l'habitude.
        // 45 % score de nuit + 55 % cœur de jour (variabilité, FC repos).
        // Durée et cœur de nuit ne sont PAS recomptés : ils n'entrent que
        // via le score de nuit, une seule fois.
        let hasAlignedHeart = metrics?.hrv != nil || metrics?.restingHR != nil
        if !hasAlignedHeart {
            result.factors.append("Récupération non calculée : pas de mesure du cœur le jour du réveil à aligner sur cette nuit.")
        } else if hrvDeltaPercent == nil && restingDelta == nil {
            result.factors.append("Récupération non calculée : pas assez de jours de référence pour le cœur (3 minimum).")
        } else {
            var heartDay = 72.0
            if let hrvDeltaPercent { heartDay += hrvDeltaPercent * 0.55 * soft }
            if let restingDelta { heartDay -= restingDelta * 2.2 * soft }
            let signalCount = (hrvDeltaPercent != nil ? 1 : 0) + (restingDelta != nil ? 1 : 0)
            if signalCount == 1 {
                heartDay = heartDay * 0.75 + 65 * 0.25 // un seul signal : ramené vers le neutre
            }
            let recoveryRaw = 0.45 * Double(sleep.value) + 0.55 * clampD(heartDay, 5, 97)
            let heartRefCount = min(hrvDeltaPercent != nil ? hrvRefCount : Int.max,
                                    restingDelta != nil ? restingRefCount : Int.max)
            var reliability = baseReliability(referenceCount: heartRefCount)
            if reliabilityIndex(reliability) > reliabilityIndex(sleepReliability) {
                reliability = sleepReliability // jamais plus fiable que la nuit
            }
            if signalCount == 1 { reliability = downgraded(reliability, by: 1) }
            result.recovery = makeScore(recoveryRaw, reliability: reliability,
                                        extraHalfWidth: signalCount == 1 ? 3 : 0)
        }

        // --- Stress estimé : au moins deux signaux du cœur comparables
        // (variabilité, FC au repos, cœur de nuit), sinon nil. Chaque
        // signal donne sa propre estimation ancrée à ≈ 20 (« Bas ») quand
        // le cœur est dans l'habitude ; on moyenne, borné 3...92 pour ne
        // jamais saturer à 0 ou 98.
        var stressEstimates: [(value: Double, refCount: Int)] = []
        if let hrvDeltaPercent {
            stressEstimates.append((20 - hrvDeltaPercent * 0.7 * soft, hrvRefCount))
        }
        if let restingDelta {
            stressEstimates.append((20 + restingDelta * 3.0 * soft, restingRefCount))
        }
        if let nightHRDelta {
            stressEstimates.append((20 + nightHRDelta * 2.4 * soft, nightHRRefCount))
        }
        if stressEstimates.count >= 2 {
            let stressRaw = clampD(stressEstimates.map(\.value).reduce(0, +)
                                   / Double(stressEstimates.count), 3, 92)
            let minRef = stressEstimates.map(\.refCount).min() ?? 3
            result.stress = makeScore(stressRaw,
                                      reliability: baseReliability(referenceCount: minRef),
                                      extraHalfWidth: stressEstimates.count == 2 ? 3 : 0)
        } else {
            result.factors.append("Stress estimé non calculé : il faut au moins deux signaux du cœur comparables à l'habitude (variabilité, FC au repos, cœur de nuit).")
        }

        // --- Réserve d'énergie : 55 % nuit + 45 % récupération (ou nuit
        // seule ramenée vers le neutre), ajustée par la dette récente.
        // La nuit en cours est déjà dans le score de nuit ; la dette
        // n'ajoute qu'un petit effet cumulatif (−2,2 points par heure de
        // dette sur 3 nuits, borné) pour ne pas la recompter en entier.
        var energyRaw: Double
        var energyDowngrades = 0
        if let recovery = result.recovery {
            energyRaw = 0.55 * Double(sleep.value) + 0.45 * Double(recovery.value)
        } else {
            energyRaw = 0.85 * Double(sleep.value) + 0.15 * 60
            energyDowngrades += 1
            result.factors.append("Énergie estimée depuis la nuit seule, récupération indisponible.")
        }
        if let debt = result.sleepDebt {
            energyRaw -= clampD(debt / 3600, -2, 6) * 2.2
            if debt > 1800 {
                result.factors.append("Dette récente : \(Fmt.duration(debt)) de sommeil en moins sur les 3 dernières nuits vs habitude.")
            } else if debt < -1800 {
                result.factors.append("Avance récente : \(Fmt.duration(-debt)) de sommeil en plus sur les 3 dernières nuits vs habitude.")
            }
        } else {
            energyDowngrades += 1
        }
        result.energy = makeScore(clampD(energyRaw, 3, 97),
                                  reliability: downgraded(sleepReliability, by: energyDowngrades),
                                  extraHalfWidth: result.recovery == nil ? 3 : 0)
        return result
    }

    // MARK: - Tendance 30 jours

    /// 30 jours calendaires jusqu'au jour inclus. Chaque jour est jugé
    /// avec ses seules références antérieures ; `nil` = trou, jamais zéro.
    static func trendSeries(endingAt day: Date, nights: [Night],
                            days: [Date: DayMetrics]) -> [TrendPoint] {
        let cal = Calendar.current
        let end = cal.startOfDay(for: day)
        var points: [TrendPoint] = []
        for offset in stride(from: 29, through: 0, by: -1) {
            guard let date = cal.date(byAdding: .day, value: -offset, to: end) else { continue }
            let dayScores = scores(for: date, nights: nights, days: days)
            points.append(TrendPoint(
                day: date,
                sleep: dayScores.sleep.map { Double($0.value) },
                recovery: dayScores.recovery.map { Double($0.value) },
                stress: dayScores.stress.map { Double($0.value) },
                restingHR: days[date]?.restingHR
            ))
        }
        return points
    }

    // MARK: - Écart lisible

    /// « stable » si l'écart tient dans l'incertitude (fourchettes qui se
    /// recouvrent ou |écart| ≤ 2), sinon « +9 » / « −6 ». `nil` si un
    /// des deux scores manque : on ne compare pas à du vide.
    static func deltaLabel(current: ScoreValue?, previous: ScoreValue?) -> String? {
        guard let current, let previous else { return nil }
        let diff = current.value - previous.value
        let rangesOverlap = current.low <= previous.high && previous.low <= current.high
        if rangesOverlap || abs(diff) <= 2 { return "stable" }
        return diff > 0 ? "+\(diff)" : "−\(abs(diff))"
    }

    // MARK: - Dette récente

    /// Somme, sur les 3 dernières nuits (jusqu'au jour inclus), de
    /// (habitude d'avant ces nuits − durée réelle). Positive = en moins
    /// que l'habitude. `nil` sans 3 nuits récentes (dernière ≤ 2 jours)
    /// et 3 nuits de référence avant elles.
    private static func sleepDebt(upTo dayStart: Date, nights: [Night]) -> TimeInterval? {
        let cal = Calendar.current
        let eligible = nights.filter { $0.day <= dayStart }.sorted { $0.day < $1.day }
        guard eligible.count >= 6, let last = eligible.last,
              let freshnessLimit = cal.date(byAdding: .day, value: -2, to: dayStart),
              last.day >= freshnessLimit else { return nil }
        let lastThree = Array(eligible.suffix(3))
        let before = Array(eligible.dropLast(3))
        guard let firstOfThree = lastThree.first,
              let habit = reference(before.map { (day: $0.day, value: $0.asleep) },
                                    before: firstOfThree.day) else { return nil }
        return lastThree.reduce(0) { $0 + (habit.median - $1.asleep) }
    }

    // MARK: - Références pondérées

    private struct Reference {
        let median: Double
        let count: Int
    }

    /// Médiane pondérée par récence des valeurs strictement antérieures
    /// au jour, aberrantes écartées. `nil` si moins de 3 références.
    private static func reference(_ series: [(day: Date, value: Double)],
                                  before dayStart: Date) -> Reference? {
        var values = series.filter { $0.day < dayStart }
        guard values.count >= 3 else { return nil }
        if values.count >= 5, let med = median(values.map(\.value)) {
            let mad = median(values.map { abs($0.value - med) }) ?? 0
            if mad > 0 {
                let threshold = 3.5 * 1.4826 * mad
                let kept = values.filter { abs($0.value - med) <= threshold }
                if kept.count >= 3 { values = kept }
            }
        }
        let weighted = values.map {
            (value: $0.value, weight: recencyWeight(day: $0.day, before: dayStart))
        }
        return Reference(median: weightedMedian(weighted), count: values.count)
    }

    /// Demi-vie 14 jours : hier pèse ~1, il y a 2 semaines ~0,5.
    private static func recencyWeight(day: Date, before dayStart: Date) -> Double {
        let daysAgo = max(0, dayStart.timeIntervalSince(day) / 86_400)
        return pow(0.5, daysAgo / 14)
    }

    private static func weightedMedian(_ pairs: [(value: Double, weight: Double)]) -> Double {
        let sorted = pairs.sorted { $0.value < $1.value }
        let half = sorted.map(\.weight).reduce(0, +) / 2
        var cumulative = 0.0
        for pair in sorted {
            cumulative += pair.weight
            if cumulative >= half { return pair.value }
        }
        return sorted.last?.value ?? 0
    }

    // MARK: - Fiabilité et fourchettes

    /// Adoucissement des écarts tant que l'historique est court :
    /// 0,72 à 3 références, plein effet (1) à partir de 15.
    private static func softening(referenceCount: Int) -> Double {
        min(1.0, 0.55 + Double(referenceCount) * 0.03)
    }

    private static func baseReliability(referenceCount: Int) -> Reliability {
        switch referenceCount {
        case ..<3: return .insuffisante
        case 3...6: return .enConstruction
        case 7...13: return .correcte
        default: return .bonne
        }
    }

    private static func reliabilityIndex(_ reliability: Reliability) -> Int {
        switch reliability {
        case .insuffisante: return 0
        case .enConstruction: return 1
        case .correcte: return 2
        case .bonne: return 3
        }
    }

    /// Baisse la fiabilité d'un ou plusieurs crans, sans descendre sous
    /// « en construction » pour un score effectivement affiché.
    private static func downgraded(_ reliability: Reliability, by steps: Int) -> Reliability {
        let index = max(1, reliabilityIndex(reliability) - steps)
        switch index {
        case 1: return .enConstruction
        case 2: return .correcte
        default: return .bonne
        }
    }

    /// Fourchette prudente : ±9 en construction, ±6 correcte, ±4 bonne,
    /// élargie par les signaux manquants (`extraHalfWidth`).
    private static func makeScore(_ raw: Double, reliability: Reliability,
                                  extraHalfWidth: Int = 0) -> ScoreValue {
        let baseHalfWidth: Int
        switch reliability {
        case .insuffisante: baseHalfWidth = 12
        case .enConstruction: baseHalfWidth = 9
        case .correcte: baseHalfWidth = 6
        case .bonne: baseHalfWidth = 4
        }
        let halfWidth = baseHalfWidth + max(0, extraHalfWidth)
        let value = Int(clampD(raw, 0, 100).rounded())
        return ScoreValue(value: value,
                          low: max(0, value - halfWidth),
                          high: min(100, value + halfWidth),
                          reliability: reliability)
    }

    // MARK: - Horloge circulaire

    private static func midpointMinutes(_ night: Night) -> Double {
        let mid = night.start.addingTimeInterval(night.span / 2)
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: mid)
        return Double(parts.hour ?? 0) * 60 + Double(parts.minute ?? 0)
            + Double(parts.second ?? 0) / 60
    }

    private static func circularMeanMinutes(_ pairs: [(minutes: Double, weight: Double)]) -> Double {
        var sinSum = 0.0
        var cosSum = 0.0
        for pair in pairs {
            let angle = pair.minutes / 1440 * 2 * Double.pi
            sinSum += sin(angle) * pair.weight
            cosSum += cos(angle) * pair.weight
        }
        var minutes = atan2(sinSum, cosSum) / (2 * Double.pi) * 1440
        if minutes < 0 { minutes += 1440 }
        return minutes
    }

    private static func circularDistanceMinutes(_ a: Double, _ b: Double) -> Double {
        let diff = abs(a - b).truncatingRemainder(dividingBy: 1440)
        return min(diff, 1440 - diff)
    }

    // MARK: - Divers

    private static func clampD(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(high, max(low, value))
    }
}
