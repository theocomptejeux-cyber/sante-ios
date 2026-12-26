import SwiftUI
import Charts

struct ResumeView: View {
    @EnvironmentObject private var health: HealthKitManager
    @EnvironmentObject private var settings: SettingsStore
    @Binding var day: Date
    @State private var sheet: ResumeSheet? = nil

    private enum ResumeSheet: Identifiable {
        case score(ScoreKind)
        case why
        case trend(TrendMeasure)
        case night
        var id: String {
            switch self {
            case .score(let kind): return "score-\(kind.shortTitle)"
            case .why: return "why"
            case .trend(let measure): return "trend-\(measure.rawValue)"
            case .night: return "night"
            }
        }
    }

    var body: some View {
        let scores = ScoreEngine.scores(for: day, nights: health.nights, days: health.days)
        let previousDay = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day
        let previous = ScoreEngine.scores(for: previousDay, nights: health.nights, days: health.days)
        let night = health.night(for: day)
        let metrics = health.metrics(for: day)
        let trend = ScoreEngine.trendSeries(endingAt: day, nights: health.nights, days: health.days)
        let alerts = heartAlertItems(day: day, metrics: metrics, night: night,
                                     nights: health.nights, settings: settings)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DayHeader(day: $day)

                // Alerte cœur anormale : toujours en entier, jamais repliée.
                ForEach(alerts) { alert in
                    AlertBanner(title: alert.title, message: alert.message)
                }

                if health.isLoading && health.nights.isEmpty {
                    ProgressView("Lecture d'Apple Santé…")
                        .tint(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                } else if night == nil && metrics == nil {
                    EmptyDayView(message: emptyMessage)
                    if let last = health.lastDayWithData,
                       !Calendar.current.isDate(last, inSameDayAs: day) {
                        Button("Dernier jour avec données : \(Fmt.dayTitle(last))") {
                            day = last
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                    }
                } else {
                    energyCard(scores: scores, previous: previous)
                    scoreTiles(scores: scores, previous: previous)

                    if let reason = scores.missingReason {
                        Text(reason)
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    whyCard(scores: scores)
                    trendsCard(trend: trend)

                    if let night {
                        SectionTitle(text: "Dernière nuit", icon: "moon.fill", color: Theme.sleep)
                        Button { sheet = .night } label: {
                            Card(tint: Theme.sleep) {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(Fmt.duration(night.asleep))
                                            .font(.title.bold()).foregroundStyle(Theme.text)
                                        Spacer()
                                        Text("\(Fmt.time(night.start)) → \(Fmt.time(night.end))")
                                            .foregroundStyle(Theme.muted)
                                        DetailChevron()
                                    }
                                    PhaseBar(night: night)
                                    Text("Efficacité \(Fmt.percent(night.efficiency)) · \(night.awakenings) réveil(s)")
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.muted)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .score(let kind):
                ScoreDetailView(kind: kind,
                                score: score(kind, in: scores),
                                explanation: explanation(kind),
                                factors: scores.factors,
                                missingReason: scores.missingReason,
                                referenceText: referenceText(scores))
            case .why:
                whySheet(scores: scores)
            case .trend(let measure):
                trendSheet(measure: measure, trend: trend)
            case .night:
                if let night { nightSheet(night: night, scores: scores) }
            }
        }
    }

    // MARK: - Cartes allégées (détail en pop-up au toucher)

    /// Réserve d'énergie réduite : anneau ~92, titre + delta sur une ligne,
    /// phrase dette de sommeil courte.
    private func energyCard(scores: Scores, previous: Scores) -> some View {
        Button { sheet = .score(.energy) } label: {
            Card(tint: Theme.energy) {
                HStack(spacing: 16) {
                    ScoreRing(title: "", value: scores.energy?.value, color: Theme.energy,
                              size: 92, suffix: " %",
                              mention: ScoreKind.energy.mention(for: scores.energy?.value))
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 8) {
                            Text("Réserve d'énergie")
                                .font(.headline).foregroundStyle(Theme.text)
                                .lineLimit(1).minimumScaleFactor(0.8)
                            DeltaPill(label: ScoreEngine.deltaLabel(current: scores.energy,
                                                                    previous: previous.energy),
                                      suffix: " vs hier")
                        }
                        Text(debtPhrase(scores.sleepDebt))
                            .font(.subheadline).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            if let energy = scores.energy {
                                ReliabilityBadge(reliability: energy.reliability)
                            }
                            Spacer()
                            DetailChevron()
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func scoreTiles(scores: Scores, previous: Scores) -> some View {
        HStack(spacing: 10) {
            tile(kind: .recovery, score: scores.recovery, previous: previous.recovery)
            tile(kind: .sleep, score: scores.sleep, previous: previous.sleep)
            tile(kind: .stress, score: scores.stress, previous: previous.stress)
        }
    }

    private func tile(kind: ScoreKind, score: ScoreValue?, previous: ScoreValue?) -> some View {
        Button { sheet = .score(kind) } label: {
            Card(tint: kind.color) {
                VStack(spacing: 8) {
                    ScoreRing(title: kind.shortTitle, value: score?.value, color: kind.color,
                              size: 72, mention: kind.mention(for: score?.value))
                    DeltaPill(label: ScoreEngine.deltaLabel(current: score,
                                                            previous: previous),
                              inverted: kind.inverted)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.plain)
    }

    /// « Pourquoi ces scores » allégé : point fort, point faible, fiabilité
    /// visible ; le détail complet est en pop-up.
    private func whyCard(scores: Scores) -> some View {
        let scored = scores.components.filter { $0.score != nil }
        let strongest = scored.max { ($0.score ?? 0) < ($1.score ?? 0) }
        let weakest = scored.min { ($0.score ?? 0) < ($1.score ?? 0) }
        return Button { sheet = .why } label: {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        IconBadge(icon: "questionmark.circle.fill", color: Theme.rem)
                        Text("Pourquoi ces scores")
                            .font(.headline).foregroundStyle(Theme.text)
                        Spacer()
                        DetailChevron()
                    }
                    if let strongest, let weakest, strongest.id != weakest.id {
                        Text("Point fort : \(strongest.name) (\(strongest.score ?? 0)) · à améliorer : \(weakest.name) (\(weakest.score ?? 0))")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let first = scores.factors.first {
                        Text(first).font(.subheadline).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(scores.missingReason ?? "Le détail apparaîtra dès que les scores seront calculables.")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 8) {
                        ReliabilityBadge(reliability: headlineReliability(scores))
                        Text(referenceText(scores))
                            .font(.caption).foregroundStyle(Theme.faint)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// Tendances 30 jours : une ligne par mesure, courbe complète en pop-up.
    private func trendsCard(trend: [TrendPoint]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: "Tendances · 30 jours", icon: "chart.line.uptrend.xyaxis",
                         color: Theme.recovery)
            Card {
                VStack(spacing: 0) {
                    ForEach(TrendMeasure.allCases) { measure in
                        Button { sheet = .trend(measure) } label: {
                            HStack(spacing: 12) {
                                IconBadge(icon: measure.icon, color: measure.color)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(measure.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.text)
                                    Text(weekComparisonText(measure: measure, trend: trend))
                                        .font(.caption).foregroundStyle(Theme.muted)
                                        .lineLimit(1).minimumScaleFactor(0.85)
                                }
                                Spacer()
                                TrendChartView(points: trend, measure: measure, compact: true)
                                    .frame(width: 92, height: 36)
                                DetailChevron()
                            }
                            .padding(.vertical, 9)
                        }
                        .buttonStyle(.plain)
                        if measure != TrendMeasure.allCases.last {
                            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Pop-ups

    private func whySheet(scores: Scores) -> some View {
        DetailSheet(title: "Pourquoi ces scores", subtitle: Fmt.dayTitle(day),
                    icon: "questionmark.circle.fill", color: Theme.rem, detents: [.large]) {
            HStack(spacing: 8) {
                ReliabilityBadge(reliability: headlineReliability(scores))
                Text(referenceText(scores)).font(.caption).foregroundStyle(Theme.muted)
            }
            if !scores.components.isEmpty {
                SectionTitle(text: "Composantes de la nuit", icon: "moon.fill", color: Theme.sleep)
                Card(tint: Theme.sleep) {
                    VStack(spacing: 16) {
                        ForEach(scores.components) { component in
                            ComponentBar(component: component)
                        }
                    }
                }
            }
            if !scores.factors.isEmpty {
                SectionTitle(text: "Ce qui a compté", icon: "list.bullet", color: Theme.rem)
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(scores.factors, id: \.self) { factor in
                            HStack(alignment: .top, spacing: 8) {
                                Circle().fill(Theme.rem).frame(width: 6, height: 6).padding(.top, 6)
                                Text(factor).font(.subheadline).foregroundStyle(Theme.text)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            if let reason = scores.missingReason {
                Text(reason).font(.subheadline).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Méthode : chaque score compare ta nuit et ton cœur aux médianes de tes nuits et jours précédents uniquement. Minimum 3 nuits de référence, écarts adoucis tant que l'historique est court, fourchette et fiabilité affichées avec chaque score. Le stress est estimé depuis la variabilité, la FC au repos et la durée de sommeil — ce n'est pas une mesure directe ni un diagnostic.")
                .font(.caption).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func trendSheet(measure: TrendMeasure, trend: [TrendPoint]) -> some View {
        let values = trend.compactMap { measure.value($0) }
        return DetailSheet(title: measure.title, subtitle: "30 derniers jours",
                           icon: measure.icon, color: measure.color, detents: [.large]) {
            if values.isEmpty {
                EmptyDayView(message: "Pas encore de mesures sur les 30 derniers jours pour cette tendance.")
            } else {
                Card(tint: measure.color) {
                    VStack(alignment: .leading, spacing: 12) {
                        TrendChartView(points: trend, measure: measure, compact: false)
                            .frame(height: 220)
                        HStack(spacing: 14) {
                            legend(color: measure.color.opacity(0.55), text: "Jour par jour")
                            legend(color: measure.color, text: "Moyenne 7 jours")
                        }
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(weekComparisonText(measure: measure, trend: trend, detailed: true))
                            .font(.subheadline).foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(values.count) jour(s) mesuré(s) sur 30 · les jours sans mesure sont des trous dans la courbe, jamais des zéros.")
                            .font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
        }
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 18, height: 4)
            Text(text).font(.caption).foregroundStyle(Theme.muted)
        }
    }

    private func nightSheet(night: Night, scores: Scores) -> some View {
        DetailSheet(title: "Dernière nuit", subtitle: Fmt.dayTitle(night.day),
                    icon: "moon.fill", color: Theme.sleep) {
            Card(tint: Theme.sleep) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Fmt.duration(night.asleep))
                                .font(.largeTitle.bold()).foregroundStyle(Theme.text)
                            Text("\(Fmt.time(night.start)) → \(Fmt.time(night.end))")
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        ScoreRing(title: "Score", value: scores.sleep?.value, color: Theme.sleep,
                                  size: 76, mention: ScoreKind.sleep.mention(for: scores.sleep?.value))
                    }
                    PhaseBar(night: night)
                    PhaseRow(label: "Profond", value: night.deep, night: night, color: Theme.sleep)
                    PhaseRow(label: "Paradoxal", value: night.rem, night: night, color: Theme.rem)
                    PhaseRow(label: "Léger", value: night.core, night: night, color: Theme.core)
                    PhaseRow(label: "Éveil", value: night.awake, night: night, color: Theme.awake)
                    Text("Efficacité \(Fmt.percent(night.efficiency)) · \(night.awakenings) réveil(s)")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                }
            }
        }
    }

    // MARK: - Aides

    private func score(_ kind: ScoreKind, in scores: Scores) -> ScoreValue? {
        switch kind {
        case .energy: return scores.energy
        case .recovery: return scores.recovery
        case .sleep: return scores.sleep
        case .stress: return scores.stress
        }
    }

    private func explanation(_ kind: ScoreKind) -> String {
        switch kind {
        case .energy:
            return "Ta réserve pour la journée, estimée depuis ta nuit, ta récupération et ta dette de sommeil, comparées à ton habitude. La fourchette dit l'incertitude : plus l'historique grandit, plus elle se resserre."
        case .recovery:
            return "À quel point ton corps a récupéré cette nuit, depuis ta variabilité cardiaque, ta FC au repos et ton sommeil, comparés à tes médianes habituelles."
        case .sleep:
            return "La qualité de ta nuit : durée, phases, efficacité, régularité et cœur pendant la nuit. Le détail des composantes est dans « Pourquoi ces scores » et dans l'onglet Sommeil."
        case .stress:
            return "Stress estimé — pas mesuré directement — depuis ta variabilité, ta FC au repos et ta durée de sommeil, comparés à ton habitude. Ce n'est pas un diagnostic."
        }
    }

    private func headlineReliability(_ scores: Scores) -> Reliability {
        scores.sleep?.reliability ?? scores.recovery?.reliability
            ?? scores.energy?.reliability ?? scores.stress?.reliability ?? .insuffisante
    }

    private func referenceText(_ scores: Scores) -> String {
        "\(scores.referenceNights) nuit(s) · \(scores.referenceDays) jour(s) de référence"
    }

    private func debtPhrase(_ debt: TimeInterval?) -> String {
        guard let debt else { return "Dette de sommeil en construction." }
        if debt > 15 * 60 {
            return "Dette de sommeil : \(Fmt.duration(debt)) à rattraper."
        }
        if debt < -15 * 60 {
            return "Sommeil d'avance : \(Fmt.duration(-debt))."
        }
        return "Pas de dette de sommeil notable."
    }

    private var emptyMessage: String {
        if Calendar.current.isDateInToday(day) {
            return "Pas encore de données aujourd'hui. Si tu viens d'autoriser Apple Santé, vérifie dans Réglages › Santé › Accès aux données que Santé a bien accès au sommeil et au cœur."
        }
        return "Pas de données ce jour-là."
    }
}

// MARK: - Alertes cœur affichées en entier

struct HeartAlertItem: Identifiable {
    let id: String
    let title: String
    let message: String
}

/// Mêmes seuils que les notifications (AlertManager), mais affichés dans
/// l'app en entier dès qu'une mesure du jour ou de la nuit les franchit.
func heartAlertItems(day: Date, metrics: DayMetrics?, night: Night?,
                     nights: [Night], settings: SettingsStore) -> [HeartAlertItem] {
    guard settings.alertsEnabled else { return [] }
    var items: [HeartAlertItem] = []
    if let resting = metrics?.restingHR, resting >= settings.restingHighThreshold {
        items.append(HeartAlertItem(
            id: "resting-high",
            title: "FC au repos élevée",
            message: "\(Int(resting.rounded())) bpm au repos (ton seuil : \(Int(settings.restingHighThreshold)) bpm). Si tu te sens mal, consulte un médecin."))
    }
    if let low = metrics?.hrMin, low <= settings.lowThreshold {
        items.append(HeartAlertItem(
            id: "hr-low",
            title: "Fréquence cardiaque basse",
            message: "Minimum du jour à \(Int(low.rounded())) bpm (ton seuil : \(Int(settings.lowThreshold)) bpm). Si tu te sens mal, consulte un médecin."))
    }
    if let night {
        if let average = night.hrAverage, average >= settings.nightAverageThreshold {
            items.append(HeartAlertItem(
                id: "night-avg",
                title: "Cœur rapide pendant la nuit",
                message: "Moyenne de \(Int(average.rounded())) bpm pendant ton sommeil (ton seuil : \(Int(settings.nightAverageThreshold)) bpm)."))
        }
        if let low = night.hrMin, low <= settings.lowThreshold {
            items.append(HeartAlertItem(
                id: "night-low",
                title: "Fréquence basse pendant la nuit",
                message: "Minimum de \(Int(low.rounded())) bpm pendant ton sommeil (ton seuil : \(Int(settings.lowThreshold)) bpm)."))
        }
        let previous = nights.filter { $0.day < night.day }.compactMap(\.hrAverage)
        if let average = night.hrAverage, previous.count >= 3,
           let med = median(previous), average > med + 10 {
            items.append(HeartAlertItem(
                id: "night-above",
                title: "Cœur de nuit au-dessus de ton habitude",
                message: "\(Int(average.rounded())) bpm en moyenne contre \(Int(med.rounded())) bpm habituellement. À surveiller si ça se répète."))
        }
    }
    return items
}

// MARK: - Sélecteur de jour façon Bevel

/// La date est le titre ; le chevron déplie la bande de 7 jours,
/// le calendrier et les raccourcis. Partagé par les trois onglets.
struct DayHeader: View {
    @Binding var day: Date
    var title: String? = nil
    var icon: String? = nil
    var color: Color = Theme.muted
    @State private var showPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title, let icon {
                HStack(spacing: 8) {
                    IconBadge(icon: icon, color: color, size: 30)
                    Text(title).font(.headline).foregroundStyle(color)
                }
                .padding(.top, 52)
            }
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showPicker.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(Fmt.dayTitle(day))
                        .font(.title2.bold())
                        .foregroundStyle(Theme.text)
                    Image(systemName: "chevron.down")
                        .font(.subheadline.bold())
                        .foregroundStyle(Theme.muted)
                        .rotationEffect(.degrees(showPicker ? 180 : 0))
                }
            }
            .buttonStyle(.plain)
            .padding(.top, title == nil ? 52 : 0)
            .padding(.trailing, 110) // laisse la capsule actualiser + engrenage respirer

            if showPicker {
                DayPickerView(day: $day) { showPicker = false }
            }
        }
    }
}

/// Choix du jour : bande de 7 jours, calendrier, raccourcis.
struct DayPickerView: View {
    @EnvironmentObject private var health: HealthKitManager
    @Binding var day: Date
    var onPick: () -> Void

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    ForEach((0..<7).reversed(), id: \.self) { offset in
                        let date = cal.date(byAdding: .day, value: -offset, to: today) ?? today
                        let hasData = health.night(for: date) != nil || health.metrics(for: date) != nil
                        let selected = cal.isDate(date, inSameDayAs: day)
                        Button {
                            day = date
                            onPick()
                        } label: {
                            VStack(spacing: 4) {
                                Text(weekdayLetter(date))
                                    .font(.caption2).foregroundStyle(selected ? .white.opacity(0.85) : Theme.muted)
                                Text("\(cal.component(.day, from: date))")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(selected ? .white : Theme.text)
                                Circle()
                                    .fill(hasData ? (selected ? .white : Theme.recovery) : Color.clear)
                                    .frame(width: 5, height: 5)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(selected ? Theme.accent : Color.white.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }
                DatePicker("Jour plus ancien", selection: $day,
                           in: ...today, displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .environment(\.locale, Locale(identifier: "fr_FR"))
                    .onChange(of: day) { _, _ in onPick() }
                HStack {
                    Button("Aujourd'hui") { day = today; onPick() }
                    Spacer()
                    if let last = health.lastDayWithData {
                        Button("Dernier jour avec données") { day = last; onPick() }
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
            }
        }
    }

    private func weekdayLetter(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEEEE"
        return f.string(from: date).uppercased()
    }
}

// MARK: - Phases de sommeil

/// Barre des phases de sommeil.
struct PhaseBar: View {
    let night: Night
    var body: some View {
        let total = max(night.span, 1)
        GeometryReader { geo in
            HStack(spacing: 2) {
                segment(night.deep, total, geo.size.width, Theme.sleep)
                segment(night.rem, total, geo.size.width, Theme.rem)
                segment(night.core, total, geo.size.width, Theme.core)
                segment(night.awake, total, geo.size.width, Theme.awake)
            }
        }
        .frame(height: 10)
        .clipShape(RoundedRectangle(cornerRadius: 5))
    }

    private func segment(_ value: TimeInterval, _ total: TimeInterval,
                         _ width: CGFloat, _ color: Color) -> some View {
        Rectangle()
            .fill(color)
            .frame(width: max(0, width * value / total - 2))
    }
}

struct PhaseRow: View {
    let label: String
    let value: TimeInterval
    let night: Night
    let color: Color
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).foregroundStyle(Theme.text)
            Spacer()
            Text(Fmt.duration(value)).foregroundStyle(Theme.text)
            Text(night.span > 0 ? Fmt.percent(value / max(night.span, 1)) : "")
                .foregroundStyle(Theme.muted)
                .frame(width: 48, alignment: .trailing)
        }
        .font(.subheadline)
    }
}

// MARK: - Tendances 30 jours

enum TrendMeasure: String, CaseIterable, Identifiable {
    case sleep, recovery, stress, restingHR
    var id: String { rawValue }

    var title: String {
        switch self {
        case .sleep: return "Sommeil"
        case .recovery: return "Récupération"
        case .stress: return "Stress estimé"
        case .restingHR: return "FC au repos"
        }
    }
    var icon: String {
        switch self {
        case .sleep: return "moon.fill"
        case .recovery: return "leaf.fill"
        case .stress: return "waveform.path.ecg"
        case .restingHR: return "heart.fill"
        }
    }
    var color: Color {
        switch self {
        case .sleep: return Theme.sleep
        case .recovery: return Theme.recovery
        case .stress: return Theme.stress
        case .restingHR: return Theme.heart
        }
    }
    var unit: String { self == .restingHR ? " bpm" : "" }
    /// Vrai quand une baisse est une bonne nouvelle.
    var inverted: Bool { self == .stress || self == .restingHR }

    func value(_ point: TrendPoint) -> Double? {
        switch self {
        case .sleep: return point.sleep
        case .recovery: return point.recovery
        case .stress: return point.stress
        case .restingHR: return point.restingHR
        }
    }
}

/// Comparaison semaine après semaine : moyenne des 7 derniers jours contre
/// les 7 précédents, jours sans mesure ignorés (jamais comptés zéro).
func weekComparisonText(measure: TrendMeasure, trend: [TrendPoint],
                        detailed: Bool = false) -> String {
    let last7 = Array(trend.suffix(7)).compactMap { measure.value($0) }
    let previous7 = Array(trend.dropLast(7).suffix(7)).compactMap { measure.value($0) }
    guard last7.count >= 2, previous7.count >= 2 else {
        return detailed
            ? "Comparaison semaine après semaine en construction : il faut au moins 2 jours mesurés dans chacune des deux semaines."
            : "Comparaison en construction"
    }
    let current = last7.reduce(0, +) / Double(last7.count)
    let previous = previous7.reduce(0, +) / Double(previous7.count)
    let delta = current - previous
    let rounded = Int(delta.rounded())
    let sign = rounded > 0 ? "+" : (rounded < 0 ? "−" : "")
    let deltaText = rounded == 0 ? "stable" : "\(sign)\(abs(rounded))\(measure.unit)"
    if detailed {
        return "Cette semaine : \(Int(current.rounded()))\(measure.unit) en moyenne (\(last7.count) jour(s) mesuré(s)), contre \(Int(previous.rounded()))\(measure.unit) la semaine précédente (\(previous7.count) jour(s)) — \(deltaText)."
    }
    return "7 j : \(Int(current.rounded()))\(measure.unit) · \(deltaText) vs sem. préc."
}

/// Courbe de tendance : jour par jour en fin, moyenne glissante 7 jours en
/// gras. Les jours sans mesure sont des trous (segments séparés), pas des 0.
struct TrendChartView: View {
    let points: [TrendPoint]
    let measure: TrendMeasure
    var compact: Bool = false

    private struct ChartPoint: Identifiable {
        let day: Date
        let value: Double
        var id: Date { day }
    }

    private struct Segment: Identifiable {
        let id: Int
        let points: [ChartPoint]
    }

    var body: some View {
        let raw = segments(from: points.map { ($0.day, measure.value($0)) })
        let average = segments(from: movingAverage())
        Chart {
            ForEach(raw) { segment in
                ForEach(segment.points) { point in
                    LineMark(x: .value("Jour", point.day),
                             y: .value(measure.title, point.value),
                             series: .value("Série", "brut-\(segment.id)"))
                        .foregroundStyle(measure.color.opacity(0.55))
                        .lineStyle(StrokeStyle(lineWidth: compact ? 1.5 : 2, lineCap: .round))
                        .interpolationMethod(.catmullRom)
                    if !compact {
                        PointMark(x: .value("Jour", point.day),
                                  y: .value(measure.title, point.value))
                            .foregroundStyle(measure.color.opacity(0.8))
                            .symbolSize(22)
                    }
                }
            }
            ForEach(average) { segment in
                ForEach(segment.points) { point in
                    LineMark(x: .value("Jour", point.day),
                             y: .value("Moyenne 7 j", point.value),
                             series: .value("Série", "moyenne-\(segment.id)"))
                        .foregroundStyle(measure.color)
                        .lineStyle(StrokeStyle(lineWidth: compact ? 2.5 : 3.5, lineCap: .round))
                        .interpolationMethod(.catmullRom)
                }
            }
        }
        .chartYScale(domain: yDomain)
        .chartXAxis { if !compact { AxisMarks() } }
        .chartYAxis { if !compact { AxisMarks() } }
        .environment(\.locale, Locale(identifier: "fr_FR"))
    }

    private var yDomain: ClosedRange<Double> {
        if measure != .restingHR { return 0...100 }
        let values = points.compactMap { measure.value($0) }
        guard let low = values.min(), let high = values.max() else { return 40...100 }
        let pad = max(4, (high - low) * 0.2)
        return max(0, low - pad)...(high + pad)
    }

    /// Moyenne des valeurs mesurées sur les 7 jours glissants (au moins 2).
    private func movingAverage() -> [(Date, Double?)] {
        points.enumerated().map { index, point in
            let window = points[max(0, index - 6)...index].compactMap { measure.value($0) }
            guard window.count >= 2 else { return (point.day, nil) }
            return (point.day, window.reduce(0, +) / Double(window.count))
        }
    }

    /// Découpe en segments contigus : un nil casse la courbe (trou honnête).
    private func segments(from series: [(Date, Double?)]) -> [Segment] {
        var result: [Segment] = []
        var current: [ChartPoint] = []
        for (day, value) in series {
            if let value {
                current.append(ChartPoint(day: day, value: value))
            } else if !current.isEmpty {
                result.append(Segment(id: result.count, points: current))
                current = []
            }
        }
        if !current.isEmpty {
            result.append(Segment(id: result.count, points: current))
        }
        return result
    }
}
