import SwiftUI

struct SommeilView: View {
    @EnvironmentObject private var health: HealthKitManager
    @EnvironmentObject private var settings: SettingsStore
    @Binding var day: Date
    @State private var sheet: SommeilSheet? = nil

    private enum SommeilSheet: Identifiable {
        case night(Date)
        case heartNight
        case advice(String)
        case allAdvices
        case plan
        case allNights
        var id: String {
            switch self {
            case .night(let date): return "night-\(date.timeIntervalSince1970)"
            case .heartNight: return "heartNight"
            case .advice(let title): return "advice-\(title)"
            case .allAdvices: return "allAdvices"
            case .plan: return "plan"
            case .allNights: return "allNights"
            }
        }
    }

    var body: some View {
        let scores = ScoreEngine.scores(for: day, nights: health.nights, days: health.days)
        let night = health.night(for: day)
        let metrics = health.metrics(for: day)
        let advices = AdviceEngine.advices(nights: health.nights, days: health.days)
        let alerts = heartAlertItems(day: day, metrics: metrics, night: night,
                                     nights: health.nights, settings: settings)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DayHeader(day: $day, title: "Sommeil", icon: "moon.fill", color: Theme.sleep)

                // Alerte cœur anormale : toujours en entier, jamais repliée.
                ForEach(alerts) { alert in
                    AlertBanner(title: alert.title, message: alert.message)
                }

                if let night {
                    thisNightCard(night: night, scores: scores)
                    heartNightCard(night: night)
                } else {
                    EmptyDayView(message: "Pas de nuit enregistrée ce jour-là.")
                }

                // Conseils personnalisés + plan du soir, allégés.
                if !advices.isEmpty {
                    SectionTitle(text: "Améliorer tes nuits", icon: "lightbulb.fill",
                                 color: Theme.energy)
                    ForEach(Array(advices.prefix(2))) { advice in
                        Button { sheet = .advice(advice.title) } label: {
                            Card(tint: Theme.energy) {
                                HStack(alignment: .top, spacing: 12) {
                                    IconBadge(icon: "lightbulb.fill", color: Theme.energy)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(advice.title)
                                            .font(.headline).foregroundStyle(Theme.text)
                                        Text(advice.detail)
                                            .font(.subheadline).foregroundStyle(Theme.muted)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }
                                    Spacer(minLength: 0)
                                    DetailChevron()
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if advices.count > 2 {
                        Button("Voir les \(advices.count) conseils") { sheet = .allAdvices }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    eveningPlanCard
                }

                // Historique nuit par nuit, allégé.
                SectionTitle(text: "Nuit par nuit", icon: "moon.stars.fill", color: Theme.sleep)
                if let averages = averagesLine {
                    Text(averages)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Card {
                    VStack(spacing: 0) {
                        let recent = recentNights()
                        ForEach(Array(recent.prefix(3))) { item in
                            nightRow(item)
                            if item.day != recent.prefix(3).last?.day { divider }
                        }
                        if recent.count > 3 {
                            Button { sheet = .allNights } label: {
                                HStack {
                                    Text("Voir les \(recent.count) nuits")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.accent)
                                    Spacer()
                                    DetailChevron()
                                }
                                .padding(.top, 10)
                            }
                            .buttonStyle(.plain)
                        }
                        if recent.isEmpty {
                            Text("Aucune nuit pour l'instant.")
                                .foregroundStyle(Theme.muted)
                                .font(.subheadline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .night(let date):
                if let selected = health.night(for: date) {
                    NightDetailSheet(night: selected,
                                     scores: ScoreEngine.scores(for: selected.day,
                                                                nights: health.nights,
                                                                days: health.days))
                }
            case .heartNight:
                if let night { heartNightSheet(night: night) }
            case .advice(let title):
                if let advice = advices.first(where: { $0.title == title }) {
                    adviceSheet(advice)
                }
            case .allAdvices:
                allAdvicesSheet(advices)
            case .plan:
                EveningPlanSheet(nights: health.nights)
            case .allNights:
                AllNightsSheet(nights: recentNights())
            }
        }
    }

    // MARK: - Cartes allégées

    /// « Cette nuit » allégée : durée, couché/réveil, anneau violet, phases.
    /// Le détail (6 composantes, impact journée) est en pop-up.
    private func thisNightCard(night: Night, scores: Scores) -> some View {
        Button { sheet = .night(night.day) } label: {
            Card(tint: Theme.sleep) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Cette nuit")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.sleep)
                            Text(Fmt.duration(night.asleep))
                                .font(.largeTitle.bold())
                                .foregroundStyle(Theme.text)
                            Text("\(Fmt.time(night.start)) → \(Fmt.time(night.end))")
                                .foregroundStyle(Theme.muted)
                            Text("Efficacité \(Fmt.percent(night.efficiency)) · \(night.awakenings) réveil(s)")
                                .font(.subheadline)
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        VStack(spacing: 6) {
                            ScoreRing(title: "Score", value: scores.sleep?.value,
                                      color: Theme.sleep, size: 84,
                                      mention: ScoreKind.sleep.mention(for: scores.sleep?.value))
                            DetailChevron()
                        }
                    }
                    PhaseBar(night: night)
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading),
                                        GridItem(.flexible(), alignment: .leading)],
                              alignment: .leading, spacing: 6) {
                        phaseLegend("Profond", night.deep, Theme.sleep)
                        phaseLegend("Paradoxal", night.rem, Theme.rem)
                        phaseLegend("Léger", night.core, Theme.core)
                        phaseLegend("Éveil", night.awake, Theme.awake)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func phaseLegend(_ label: String, _ value: TimeInterval, _ color: Color) -> some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).foregroundStyle(Theme.muted)
            Text(Fmt.duration(value)).fontWeight(.semibold).foregroundStyle(Theme.text)
        }
        .font(.caption)
    }

    private func heartNightCard(night: Night) -> some View {
        Button { sheet = .heartNight } label: {
            Card(tint: Theme.heart) {
                HStack(spacing: 12) {
                    IconBadge(icon: "heart.fill", color: Theme.heart, size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Cœur pendant la nuit")
                            .font(.headline).foregroundStyle(Theme.text)
                        if let average = night.hrAverage {
                            Text("\(Int(average.rounded())) bpm en moyenne" +
                                 (night.hrMin != nil && night.hrMax != nil
                                  ? " · plage \(Int(night.hrMin!.rounded()))–\(Int(night.hrMax!.rounded())) bpm" : ""))
                                .font(.subheadline).foregroundStyle(Theme.muted)
                        } else {
                            Text("Pas assez de mesures du cœur cette nuit-là.")
                                .font(.subheadline).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                    DetailChevron()
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var eveningPlanCard: some View {
        Button { sheet = .plan } label: {
            Card(tint: Theme.sleep) {
                HStack(spacing: 12) {
                    IconBadge(icon: "bed.double.fill", color: Theme.sleep, size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Plan du soir")
                            .font(.headline).foregroundStyle(Theme.text)
                        if let target = AdviceEngine.targetBedtime(
                            nights: health.nights,
                            offsetMinutes: settings.bedtimeOffsetMinutes) {
                            Text("Coucher visé : \(Fmt.time(target)) · \(planDoneCount)/3 étapes faites")
                                .font(.subheadline).foregroundStyle(Theme.muted)
                        } else {
                            Text("Le plan apparaîtra après quelques nuits enregistrées.")
                                .font(.subheadline).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 0)
                    DetailChevron()
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var planDoneCount: Int {
        let key = ISO8601DateFormatter().string(from: Calendar.current.startOfDay(for: Date()))
        return settings.eveningPlanDone[key]?.count ?? 0
    }

    private func nightRow(_ item: Night) -> some View {
        let itemScores = ScoreEngine.scores(for: item.day, nights: health.nights, days: health.days)
        return Button { sheet = .night(item.day) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Fmt.dayTitle(item.day))
                        .foregroundStyle(Theme.text)
                    Text("\(Fmt.time(item.start)) → \(Fmt.time(item.end)) · \(item.awakenings) réveil(s)" +
                         (item.hrAverage.map { " · cœur \(Int($0.rounded())) bpm" } ?? ""))
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Text(Fmt.duration(item.asleep))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Text(itemScores.sleep.map { "\($0.value)" } ?? "—")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.sleep)
                    .frame(width: 36, alignment: .trailing)
                DetailChevron()
            }
            .font(.subheadline)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Pop-ups

    private func heartNightSheet(night: Night) -> some View {
        DetailSheet(title: "Cœur pendant la nuit", subtitle: Fmt.dayTitle(night.day),
                    icon: "heart.fill", color: Theme.heart) {
            if let average = night.hrAverage {
                Card(tint: Theme.heart) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            heartTile("Moyenne", average)
                            if let low = night.hrMin { heartTile("Minimum", low) }
                            if let high = night.hrMax { heartTile("Maximum", high) }
                        }
                        Text(nightVerdict(night: night))
                            .font(.subheadline).foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("Mesuré pendant ta nuit principale, hors 15 premières et dernières minutes (pics du coucher et du réveil). Ton seuil d'alerte de nuit : \(Int(settings.nightAverageThreshold)) bpm, réglable dans les Paramètres. Ce n'est pas un diagnostic.")
                    .font(.caption).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                EmptyDayView(message: "Pas assez de mesures du cœur cette nuit-là pour calculer une moyenne fiable.")
            }
        }
    }

    private func heartTile(_ label: String, _ value: Double) -> some View {
        VStack(spacing: 2) {
            Text("\(Int(value.rounded()))")
                .font(.title3.bold()).foregroundStyle(Theme.heart)
            Text("\(label) · bpm").font(.caption).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }

    private func adviceSheet(_ advice: Advice) -> some View {
        DetailSheet(title: advice.title, icon: "lightbulb.fill", color: Theme.energy) {
            Card(tint: Theme.energy) {
                Text(advice.detail)
                    .font(.body).foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Conseil calculé depuis tes vraies nuits et ton cœur, comparés à ton habitude — jamais un conseil générique inventé.")
                .font(.caption).foregroundStyle(Theme.muted)
        }
    }

    private func allAdvicesSheet(_ advices: [Advice]) -> some View {
        DetailSheet(title: "Améliorer tes nuits", subtitle: "\(advices.count) conseils personnalisés",
                    icon: "lightbulb.fill", color: Theme.energy, detents: [.large]) {
            ForEach(advices) { advice in
                Card(tint: Theme.energy) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(advice.title).font(.headline).foregroundStyle(Theme.text)
                        Text(advice.detail).font(.subheadline).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: - Aides

    private var divider: some View {
        Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
    }

    private func recentNights() -> [Night] {
        health.nights
            .filter { $0.day <= Calendar.current.startOfDay(for: day) }
            .sorted { $0.day > $1.day }
    }

    private func nightVerdict(night: Night) -> String {
        guard let average = night.hrAverage else { return "" }
        if average >= settings.nightAverageThreshold {
            return "Moyenne au-dessus de ton seuil d'alerte (\(Int(settings.nightAverageThreshold)) bpm)."
        }
        let previous = health.nights.filter { $0.day < night.day }.compactMap(\.hrAverage)
        if previous.count >= 3, let med = median(previous), average > med + 10 {
            return "Au-dessus de ton habitude (\(Int(med.rounded())) bpm). À surveiller si ça se répète."
        }
        return "Rien d'anormal détecté cette nuit-là."
    }

    private var averagesLine: String? {
        let recent = health.nights
            .filter { $0.day <= Calendar.current.startOfDay(for: day) }
            .suffix(7)
        guard recent.count >= 3 else { return nil }
        let avgDuration = recent.map(\.asleep).reduce(0, +) / Double(recent.count)
        let avgEfficiency = recent.map(\.efficiency).reduce(0, +) / Double(recent.count)
        return "Moyennes \(recent.count) nuits : \(Fmt.duration(avgDuration)) · efficacité \(Fmt.percent(avgEfficiency))"
    }
}

// MARK: - Détail d'une nuit (pop-up)

/// Détail complet d'une nuit : phases, 6 composantes du score (barres,
/// poids, détail), impact sur la journée.
struct NightDetailSheet: View {
    let night: Night
    let scores: Scores
    var body: some View {
        DetailSheet(title: "Cette nuit", subtitle: Fmt.dayTitle(night.day),
                    icon: "moon.fill", color: Theme.sleep, detents: [.large]) {
            NightDetailContent(night: night, scores: scores)
        }
    }
}

struct NightDetailContent: View {
    let night: Night
    let scores: Scores

    var body: some View {
        Card(tint: Theme.sleep) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Fmt.duration(night.asleep))
                            .font(.largeTitle.bold())
                            .foregroundStyle(Theme.text)
                        Text("\(Fmt.time(night.start)) → \(Fmt.time(night.end))")
                            .foregroundStyle(Theme.muted)
                        Text("Efficacité \(Fmt.percent(night.efficiency)) · \(night.awakenings) réveil(s)")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    ScoreRing(title: "Score", value: scores.sleep?.value, color: Theme.sleep,
                              size: 84, mention: ScoreKind.sleep.mention(for: scores.sleep?.value))
                }
                PhaseBar(night: night)
                PhaseRow(label: "Profond", value: night.deep, night: night, color: Theme.sleep)
                PhaseRow(label: "Paradoxal", value: night.rem, night: night, color: Theme.rem)
                PhaseRow(label: "Léger", value: night.core, night: night, color: Theme.core)
                PhaseRow(label: "Éveil", value: night.awake, night: night, color: Theme.awake)
                if let sleep = scores.sleep {
                    HStack(spacing: 8) {
                        ReliabilityBadge(reliability: sleep.reliability)
                        Text("Fourchette \(sleep.low)–\(sleep.high)")
                            .font(.caption).foregroundStyle(Theme.muted)
                    }
                } else if let reason = scores.missingReason {
                    Text(reason).font(.footnote).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }

        SectionTitle(text: "Les composantes du score", icon: "slider.horizontal.3",
                     color: Theme.sleep)
        if scores.components.isEmpty {
            EmptyDayView(message: "Les composantes apparaîtront dès que le score sera calculable (au moins 3 nuits de référence).")
        } else {
            Card(tint: Theme.sleep) {
                VStack(spacing: 16) {
                    ForEach(scores.components) { component in
                        ComponentBar(component: component)
                    }
                }
            }
        }

        SectionTitle(text: "Impact sur ta journée", icon: "sun.max.fill", color: Theme.energy)
        Card {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    impactTile(kind: .recovery, score: scores.recovery)
                    impactTile(kind: .energy, score: scores.energy)
                    impactTile(kind: .stress, score: scores.stress)
                }
                Text(impactPhrase)
                    .font(.subheadline).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func impactTile(kind: ScoreKind, score: ScoreValue?) -> some View {
        VStack(spacing: 2) {
            Text(score.map { "\($0.value)\(kind.suffix)" } ?? "—")
                .font(.title3.bold())
                .foregroundStyle(kind.color)
            Text(kind.shortTitle).font(.caption).foregroundStyle(Theme.muted)
            if let mention = kind.mention(for: score?.value) {
                Text(mention).font(.caption2.weight(.bold)).foregroundStyle(kind.color)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(kind.color.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
    }

    private var impactPhrase: String {
        guard let sleep = scores.sleep else {
            return scores.missingReason
                ?? "L'impact sur la journée sera calculable avec davantage de nuits de référence."
        }
        switch sleep.value {
        case 75...:
            return "Bonne nuit : récupération et énergie partent sur de bonnes bases aujourd'hui."
        case 55..<75:
            return "Nuit correcte : journée normale, sans forcer si la récupération est basse."
        case 40..<55:
            return "Nuit moyenne : lève un peu le pied aujourd'hui et vise un coucher plus tôt ce soir."
        default:
            return "Nuit difficile : journée douce conseillée, et priorité au sommeil ce soir pour rattraper."
        }
    }
}

/// Toutes les nuits en pop-up ; toucher une nuit affiche son détail.
struct AllNightsSheet: View {
    @EnvironmentObject private var health: HealthKitManager
    let nights: [Night]
    @State private var selected: Night? = nil

    var body: some View {
        DetailSheet(title: selected == nil ? "Nuit par nuit" : "Cette nuit",
                    subtitle: selected.map { Fmt.dayTitle($0.day) }
                        ?? "\(nights.count) nuits enregistrées",
                    icon: "moon.stars.fill", color: Theme.sleep, detents: [.large]) {
            if let selected {
                Button {
                    self.selected = nil
                } label: {
                    Label("Toutes les nuits", systemImage: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
                NightDetailContent(night: selected,
                                   scores: ScoreEngine.scores(for: selected.day,
                                                              nights: health.nights,
                                                              days: health.days))
            } else {
                Card {
                    VStack(spacing: 0) {
                        ForEach(nights) { item in
                            let itemScores = ScoreEngine.scores(for: item.day,
                                                                nights: health.nights,
                                                                days: health.days)
                            Button { selected = item } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(Fmt.dayTitle(item.day))
                                            .foregroundStyle(Theme.text)
                                        Text("\(Fmt.time(item.start)) → \(Fmt.time(item.end)) · \(item.awakenings) réveil(s)" +
                                             (item.hrAverage.map { " · cœur \(Int($0.rounded())) bpm" } ?? ""))
                                            .font(.caption)
                                            .foregroundStyle(Theme.muted)
                                    }
                                    Spacer()
                                    Text(Fmt.duration(item.asleep))
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(Theme.text)
                                    Text(itemScores.sleep.map { "\($0.value)" } ?? "—")
                                        .font(.body.weight(.bold))
                                        .foregroundStyle(Theme.sleep)
                                        .frame(width: 36, alignment: .trailing)
                                    DetailChevron()
                                }
                                .font(.subheadline)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.plain)
                            if item.day != nights.last?.day {
                                Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
                            }
                        }
                        if nights.isEmpty {
                            Text("Aucune nuit pour l'instant.")
                                .foregroundStyle(Theme.muted).font(.subheadline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Plan du soir (pop-up)

struct EveningPlanSheet: View {
    @EnvironmentObject private var settings: SettingsStore
    let nights: [Night]

    var body: some View {
        DetailSheet(title: "Plan du soir", icon: "bed.double.fill", color: Theme.sleep) {
            if let target = AdviceEngine.targetBedtime(nights: nights,
                                                       offsetMinutes: settings.bedtimeOffsetMinutes) {
                Card(tint: Theme.sleep) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Coucher visé").font(.subheadline).foregroundStyle(Theme.muted)
                                Text(Fmt.time(target))
                                    .font(.title.bold()).foregroundStyle(Theme.text)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Stepper("", value: $settings.bedtimeOffsetMinutes,
                                        in: -120...60, step: 15)
                                    .labelsHidden()
                                Text("ajuster par 15 min")
                                    .font(.caption2).foregroundStyle(Theme.faint)
                            }
                        }
                        planStep("Écrans en mode nuit", minutesBefore: 60, target: target)
                        planStep("Douche tiède, chambre fraîche", minutesBefore: 30, target: target)
                        planStep("Au lit, téléphone loin", minutesBefore: 0, target: target)
                    }
                }
                Text("Coucher visé calculé depuis ton heure de coucher médiane récente. Coche les étapes au fil de la soirée ; elles repartent à zéro demain.")
                    .font(.caption).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                EmptyDayView(message: "Le plan apparaîtra après quelques nuits enregistrées.")
            }
        }
    }

    private func planStep(_ label: String, minutesBefore: Int, target: Date) -> some View {
        let key = ISO8601DateFormatter().string(from: Calendar.current.startOfDay(for: Date()))
        let done = settings.eveningPlanDone[key]?.contains(label) ?? false
        let when = target.addingTimeInterval(-Double(minutesBefore) * 60)
        return Button {
            var today = settings.eveningPlanDone[key] ?? []
            if done { today.removeAll { $0 == label } } else { today.append(label) }
            settings.eveningPlanDone[key] = today
        } label: {
            HStack(spacing: 10) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(done ? Theme.recovery : Theme.muted)
                Text(label)
                    .foregroundStyle(done ? Theme.muted : Theme.text)
                    .strikethrough(done)
                Spacer()
                Text(Fmt.time(when)).foregroundStyle(Theme.muted)
            }
            .font(.subheadline)
        }
        .buttonStyle(.plain)
    }
}
