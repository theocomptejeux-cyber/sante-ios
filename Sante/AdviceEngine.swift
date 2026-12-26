import Foundation

/// Conseils personnalisés, déclenchés uniquement par les chiffres réels.
/// Sans assez de nuits, aucun conseil n'est inventé.
enum AdviceEngine {

    static func advices(nights: [Night], days: [Date: DayMetrics]) -> [Advice] {
        guard nights.count >= 4, let last = nights.last else { return [] }
        let previous = Array(nights.dropLast())
        var result: [Advice] = []

        if let medianDuration = median(previous.map(\.asleep)),
           last.asleep < medianDuration - 45 * 60 {
            result.append(Advice(
                title: "Rattrape du sommeil ce soir",
                detail: "Dernière nuit : \(Fmt.duration(last.asleep)), soit \(Fmt.duration(medianDuration - last.asleep)) de moins que ton habitude (\(Fmt.duration(medianDuration))). Couche-toi plus tôt ce soir."))
        }

        // Régularité des horaires de coucher.
        let bedtimes = nights.suffix(7).map { minutesFromNoon($0.start) }
        if bedtimes.count >= 4, let med = median(bedtimes) {
            let spread = bedtimes.map { abs($0 - med) }.max() ?? 0
            if spread > 90 {
                result.append(Advice(
                    title: "Régularise tes horaires",
                    detail: "Tes couchers des 7 dernières nuits varient de plus de \(Fmt.duration(spread * 60)) autour de ton heure habituelle. Un coucher régulier aide l'endormissement."))
            }
        }

        if last.efficiency < 0.88 {
            result.append(Advice(
                title: "Réduis le temps éveillé au lit",
                detail: "Efficacité de la dernière nuit : \(Fmt.percent(last.efficiency)) (\(Fmt.duration(last.awake)) éveillé). Écrans coupés 30 min avant le coucher et chambre fraîche peuvent aider."))
        }

        if last.awakenings >= 5 {
            result.append(Advice(
                title: "Beaucoup de réveils cette nuit",
                detail: "\(last.awakenings) réveils détectés. Évite l'alcool et les repas lourds le soir, ils fragmentent le sommeil."))
        }

        let restorative = last.asleep > 0 ? (last.deep + last.rem) / last.asleep : 0
        if restorative < 0.30, last.asleep > 0 {
            result.append(Advice(
                title: "Protège ton sommeil profond",
                detail: "Profond + paradoxal : seulement \(Fmt.percent(restorative)) de la nuit. La caféine après 14 h et les siestes tardives le réduisent."))
        }

        let refResting = days.values.filter { $0.day < last.day }.compactMap(\.restingHR)
        if let today = days[last.day]?.restingHR, let med = median(refResting), today > med + 6 {
            result.append(Advice(
                title: "Journée douce aujourd'hui",
                detail: "FC au repos à \(String(format: "%.0f", today)) bpm, \(String(format: "%.0f", today - med)) bpm au-dessus de ton habitude : signe de fatigue, lève le pied."))
        }

        return Array(result.prefix(4))
    }

    /// Coucher visé : coucher médian récent + décalage réglable.
    static func targetBedtime(nights: [Night], offsetMinutes: Int) -> Date? {
        let recent = Array(nights.suffix(7))
        guard recent.count >= 3,
              let med = median(recent.map { minutesFromNoon($0.start) }) else { return nil }
        let cal = Calendar.current
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
        var target = noon.addingTimeInterval((med + Double(offsetMinutes)) * 60)
        if target < Date().addingTimeInterval(-6 * 3600) {
            target = target.addingTimeInterval(24 * 3600)
        }
        return target
    }

    /// Minutes depuis midi : évite le piège de minuit pour les médianes.
    private static func minutesFromNoon(_ date: Date) -> Double {
        let cal = Calendar.current
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
        var delta = date.timeIntervalSince(noon) / 60
        if delta < -720 { delta += 1440 }
        return delta
    }
}
