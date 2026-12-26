import SwiftUI
import Charts

struct CoeurView: View {
    @EnvironmentObject private var health: HealthKitManager
    @EnvironmentObject private var settings: SettingsStore
    @Binding var day: Date
    @State private var sheet: CoeurSheet? = nil

    private enum CoeurSheet: Identifiable {
        case stress
        case measure(String)
        case history
        var id: String {
            switch self {
            case .stress: return "stress"
            case .measure(let id): return "measure-\(id)"
            case .history: return "history"
            }
        }
    }

    /// Une mesure du cœur : identité couleur, valeur du jour, historique.
    private struct HeartMeasure: Identifiable {
        let id: String
        let title: String
        let icon: String
        let color: Color
        let unit: String
        let decimals: Int
        let note: String
        let value: (DayMetrics) -> Double?
        /// Comparer à la médiane habituelle (FC repos, VFC, température).
        var compareToHabit: Bool = false

        func format(_ value: Double) -> String {
            String(format: "%.\(decimals)f", value) + " " + unit
        }
    }

    private var measures: [HeartMeasure] {
        [
            HeartMeasure(id: "resting", title: "FC au repos", icon: "heart.fill",
                         color: Theme.heart, unit: "bpm", decimals: 0,
                         note: "Ta fréquence cardiaque au repos, mesurée par Apple Santé. Une hausse durable au-dessus de ton habitude peut signaler fatigue ou début de maladie.",
                         value: { $0.restingHR }, compareToHabit: true),
            HeartMeasure(id: "hrv", title: "Variabilité (VFC)", icon: "waveform.path.ecg",
                         color: Theme.recovery, unit: "ms", decimals: 0,
                         note: "La variation entre deux battements (SDNN). Plus elle est haute par rapport à ton habitude, mieux ton corps récupère en général.",
                         value: { $0.hrv }, compareToHabit: true),
            HeartMeasure(id: "average", title: "Fréquence moyenne", icon: "heart.text.square.fill",
                         color: Theme.heart, unit: "bpm", decimals: 0,
                         note: "Moyenne de toutes les mesures de fréquence cardiaque du jour.",
                         value: { $0.hrAverage }),
            HeartMeasure(id: "min", title: "Minimum du jour", icon: "arrow.down.heart.fill",
                         color: Theme.rem, unit: "bpm", decimals: 0,
                         note: "La fréquence la plus basse mesurée ce jour-là, souvent pendant le sommeil.",
                         value: { $0.hrMin }),
            HeartMeasure(id: "max", title: "Maximum du jour", icon: "arrow.up.heart.fill",
                         color: Theme.stress, unit: "bpm", decimals: 0,
                         note: "La fréquence la plus haute mesurée ce jour-là, souvent pendant un effort.",
                         value: { $0.hrMax }),
            HeartMeasure(id: "spo2", title: "SpO2", icon: "lungs.fill",
                         color: Theme.rem, unit: "%", decimals: 0,
                         note: "Saturation en oxygène du sang, quand l'appareil la mesure.",
                         value: { $0.spo2.map { $0 * 100 } }),
            HeartMeasure(id: "respiratory", title: "Respiration", icon: "wind",
                         color: Theme.core, unit: "/min", decimals: 1,
                         note: "Fréquence respiratoire moyenne, surtout mesurée pendant le sommeil.",
                         value: { $0.respiratoryRate }),
            HeartMeasure(id: "wristTemp", title: "Température au poignet", icon: "thermometer.medium",
                         color: Theme.energy, unit: "°C", decimals: 1,
                         note: "Température cutanée au poignet pendant le sommeil, quand l'appareil la mesure. C'est l'écart à ton habitude qui compte, pas la valeur absolue.",
                         value: { $0.wristTemp }, compareToHabit: true)
        ]
    }

    var body: some View {
        let scores = ScoreEngine.scores(for: day, nights: health.nights, days: health.days)
        let previousDay = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day
        let previous = ScoreEngine.scores(for: previousDay, nights: health.nights, days: health.days)
        let metrics = health.metrics(for: day)
        let night = health.night(for: day)
        let alerts = heartAlertItems(day: day, metrics: metrics, night: night,
                                     nights: health.nights, settings: settings)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DayHeader(day: $day, title: "Cœur", icon: "heart.fill", color: Theme.heart)

                // Alerte cœur anormale : toujours en entier, jamais repliée.
                ForEach(alerts) { alert in
                    AlertBanner(title: alert.title, message: alert.message)
                }

                // Score de stress en tête, même calcul que dans le Résumé.
                Button { sheet = .stress } label: {
                    Card(tint: Theme.stress) {
                        HStack(spacing: 16) {
                            ScoreRing(title: "", value: scores.stress?.value, color: Theme.stress,
                                      size: 92,
                                      mention: ScoreKind.stress.mention(for: scores.stress?.value))
                            VStack(alignment: .leading, spacing: 7) {
                                HStack(spacing: 8) {
                                    Text("Stress estimé")
                                        .font(.headline).foregroundStyle(Theme.text)
                                    DeltaPill(label: ScoreEngine.deltaLabel(current: scores.stress,
                                                                            previous: previous.stress),
                                              inverted: true, suffix: " vs hier")
                                }
                                Text("Estimé depuis ta variabilité, ta FC au repos et ta nuit, comparés à ton habitude. Pas une mesure directe.")
                                    .font(.subheadline).foregroundStyle(Theme.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack {
                                    if let stress = scores.stress {
                                        ReliabilityBadge(reliability: stress.reliability)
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

                SectionTitle(text: "Tes mesures", icon: "heart.fill", color: Theme.heart)
                if let metrics {
                    Card {
                        VStack(spacing: 0) {
                            ForEach(measures) { measure in
                                measureRow(measure, metrics: metrics)
                                if measure.id != measures.last?.id { divider }
                            }
                        }
                    }
                } else {
                    EmptyDayView(message: "Pas de mesures du cœur ce jour-là.")
                }

                SectionTitle(text: "Historique", icon: "clock.arrow.circlepath", color: Theme.heart)
                Button { sheet = .history } label: {
                    Card {
                        VStack(spacing: 0) {
                            let recent = recentDays(limit: 7)
                            ForEach(recent, id: \.day) { item in
                                HStack {
                                    Text(Fmt.dayTitle(item.day))
                                        .foregroundStyle(Theme.text)
                                    Spacer()
                                    Text(item.restingHR.map { "repos \(Int($0.rounded())) bpm" } ?? "—")
                                        .foregroundStyle(Theme.heart)
                                    Text(item.hrv.map { "VFC \(Int($0.rounded())) ms" } ?? "")
                                        .foregroundStyle(Theme.recovery)
                                }
                                .font(.subheadline)
                                .padding(.vertical, 8)
                                if item.day != recent.last?.day { divider }
                            }
                            if recent.isEmpty {
                                Text("Aucun historique pour l'instant.")
                                    .foregroundStyle(Theme.muted)
                                    .font(.subheadline)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                HStack {
                                    Text("Voir tout l'historique")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.accent)
                                    Spacer()
                                    DetailChevron()
                                }
                                .padding(.top, 10)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .stress:
                ScoreDetailView(kind: .stress, score: scores.stress,
                                explanation: "Stress estimé — pas mesuré directement — depuis ta variabilité, ta FC au repos et ta durée de sommeil, comparés à ton habitude. Ce n'est pas un diagnostic.",
                                factors: scores.factors,
                                missingReason: scores.missingReason,
                                referenceText: "\(scores.referenceNights) nuit(s) · \(scores.referenceDays) jour(s) de référence")
            case .measure(let id):
                if let measure = measures.first(where: { $0.id == id }) {
                    measureSheet(measure, metrics: metrics)
                }
            case .history:
                historySheet()
            }
        }
    }

    // MARK: - Lignes et pop-ups

    private func measureRow(_ measure: HeartMeasure, metrics: DayMetrics) -> some View {
        let value = measure.value(metrics)
        return Button { sheet = .measure(measure.id) } label: {
            HStack(spacing: 12) {
                IconBadge(icon: measure.icon, color: measure.color)
                Text(measure.title).foregroundStyle(Theme.text)
                Spacer()
                if let value {
                    if measure.compareToHabit, let reference = habitMedian(measure) {
                        let delta = value - reference
                        Text("\(delta >= 0 ? "+" : "−")\(String(format: "%.\(measure.decimals)f", abs(delta))) vs habitude")
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                    }
                    Text(measure.format(value))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.text)
                } else {
                    Text("non mesuré").foregroundStyle(Theme.muted)
                }
                DetailChevron()
            }
            .font(.subheadline)
            .padding(.vertical, 9)
        }
        .buttonStyle(.plain)
    }

    private func measureSheet(_ measure: HeartMeasure, metrics: DayMetrics?) -> some View {
        let value = metrics.flatMap { measure.value($0) }
        let series = dailySeries(measure, days: 30)
        let measured = series.compactMap { $0.value }
        return DetailSheet(title: measure.title, subtitle: Fmt.dayTitle(day),
                           icon: measure.icon, color: measure.color, detents: [.large]) {
            Card(tint: measure.color) {
                VStack(alignment: .leading, spacing: 8) {
                    if let value {
                        Text(measure.format(value))
                            .font(.largeTitle.bold()).foregroundStyle(Theme.text)
                        if measure.compareToHabit, let reference = habitMedian(measure) {
                            let delta = value - reference
                            Text("\(delta >= 0 ? "+" : "−")\(String(format: "%.\(measure.decimals)f", abs(delta))) \(measure.unit) par rapport à ton habitude (\(measure.format(reference)))")
                                .font(.subheadline).foregroundStyle(Theme.muted)
                        }
                    } else {
                        Text("Non mesuré ce jour-là.")
                            .font(.headline).foregroundStyle(Theme.text)
                        Text("Aucune valeur n'est inventée : la mesure apparaîtra quand Apple Santé la fournira.")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                    }
                }
            }
            Text(measure.note)
                .font(.subheadline).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if measured.count >= 2 {
                SectionTitle(text: "30 derniers jours", icon: "chart.line.uptrend.xyaxis",
                             color: measure.color)
                Card(tint: measure.color) {
                    VStack(alignment: .leading, spacing: 10) {
                        HistoryChartView(series: series, color: measure.color)
                            .frame(height: 180)
                        Text("En gras : moyenne glissante sur 7 jours. Les jours sans mesure sont des trous, jamais des zéros.")
                            .font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
            SectionTitle(text: "Historique récent", icon: "clock.arrow.circlepath", color: measure.color)
            Card {
                VStack(spacing: 0) {
                    let rows = recentDays(limit: 14).filter { measure.value($0) != nil }
                    ForEach(rows, id: \.day) { item in
                        HStack {
                            Text(Fmt.dayTitle(item.day)).foregroundStyle(Theme.text)
                            Spacer()
                            Text(measure.value(item).map { measure.format($0) } ?? "—")
                                .font(.body.weight(.semibold)).foregroundStyle(measure.color)
                        }
                        .font(.subheadline)
                        .padding(.vertical, 8)
                        if item.day != rows.last?.day { divider }
                    }
                    if rows.isEmpty {
                        Text("Aucune mesure récente pour l'instant.")
                            .foregroundStyle(Theme.muted).font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func historySheet() -> some View {
        let resting = measures[0]
        let series = dailySeries(resting, days: 30)
        return DetailSheet(title: "Historique du cœur", subtitle: "30 derniers jours",
                           icon: "clock.arrow.circlepath", color: Theme.heart, detents: [.large]) {
            if series.compactMap({ $0.value }).count >= 2 {
                SectionTitle(text: "FC au repos", icon: "heart.fill", color: Theme.heart)
                Card(tint: Theme.heart) {
                    VStack(alignment: .leading, spacing: 10) {
                        HistoryChartView(series: series, color: Theme.heart)
                            .frame(height: 180)
                        Text("En gras : moyenne glissante sur 7 jours. Les jours sans mesure sont des trous, jamais des zéros.")
                            .font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
            Card {
                VStack(spacing: 0) {
                    let rows = recentDays(limit: 30)
                    ForEach(rows, id: \.day) { item in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Fmt.dayTitle(item.day)).foregroundStyle(Theme.text)
                                Text(historyDetail(item))
                                    .font(.caption).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Text(item.restingHR.map { "\(Int($0.rounded())) bpm" } ?? "—")
                                .font(.body.weight(.semibold)).foregroundStyle(Theme.heart)
                        }
                        .font(.subheadline)
                        .padding(.vertical, 8)
                        if item.day != rows.last?.day { divider }
                    }
                    if rows.isEmpty {
                        Text("Aucun historique pour l'instant.")
                            .foregroundStyle(Theme.muted).font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func historyDetail(_ item: DayMetrics) -> String {
        var parts: [String] = []
        if let hrv = item.hrv { parts.append("VFC \(Int(hrv.rounded())) ms") }
        if let avg = item.hrAverage { parts.append("moy. \(Int(avg.rounded())) bpm") }
        if let spo2 = item.spo2 { parts.append("SpO2 \(Int((spo2 * 100).rounded())) %") }
        if let temp = item.wristTemp { parts.append(String(format: "%.1f °C", temp)) }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    // MARK: - Données

    private var divider: some View {
        Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
    }

    private func recentDays(limit: Int) -> [DayMetrics] {
        Array(health.days.values
            .filter { $0.day <= Calendar.current.startOfDay(for: day) }
            .sorted { $0.day > $1.day }
            .prefix(limit))
    }

    /// Médiane des jours précédents uniquement.
    private func habitMedian(_ measure: HeartMeasure) -> Double? {
        let start = Calendar.current.startOfDay(for: day)
        let values = health.days.values
            .filter { $0.day < start }
            .compactMap { measure.value($0) }
        guard values.count >= 3 else { return nil }
        return median(values)
    }

    /// Série calendaire avec trous (nil) pour les jours sans mesure.
    private func dailySeries(_ measure: HeartMeasure, days count: Int)
        -> [(day: Date, value: Double?)] {
        let cal = Calendar.current
        let end = cal.startOfDay(for: day)
        return (0..<count).reversed().map { offset in
            let date = cal.date(byAdding: .day, value: -offset, to: end) ?? end
            return (date, health.metrics(for: date).flatMap { measure.value($0) })
        }
    }
}

/// Courbe d'historique d'une mesure : jour par jour en fin, moyenne
/// glissante 7 jours en gras, trous honnêtes pour les jours sans mesure.
struct HistoryChartView: View {
    let series: [(day: Date, value: Double?)]
    let color: Color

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
        let raw = segments(from: series)
        let average = segments(from: movingAverage())
        Chart {
            ForEach(raw) { segment in
                ForEach(segment.points) { point in
                    LineMark(x: .value("Jour", point.day),
                             y: .value("Valeur", point.value),
                             series: .value("Série", "brut-\(segment.id)"))
                        .foregroundStyle(color.opacity(0.55))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        .interpolationMethod(.catmullRom)
                    PointMark(x: .value("Jour", point.day),
                              y: .value("Valeur", point.value))
                        .foregroundStyle(color.opacity(0.8))
                        .symbolSize(22)
                }
            }
            ForEach(average) { segment in
                ForEach(segment.points) { point in
                    LineMark(x: .value("Jour", point.day),
                             y: .value("Moyenne 7 j", point.value),
                             series: .value("Série", "moyenne-\(segment.id)"))
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .interpolationMethod(.catmullRom)
                }
            }
        }
        .chartYScale(domain: yDomain)
        .environment(\.locale, Locale(identifier: "fr_FR"))
    }

    private var yDomain: ClosedRange<Double> {
        let values = series.compactMap { $0.value }
        guard let low = values.min(), let high = values.max() else { return 0...100 }
        let pad = max((high - low) * 0.2, high * 0.02, 0.5)
        return (low - pad)...(high + pad)
    }

    private func movingAverage() -> [(day: Date, value: Double?)] {
        series.enumerated().map { index, point in
            let window = series[max(0, index - 6)...index].compactMap { $0.value }
            guard window.count >= 2 else { return (point.day, nil) }
            return (point.day, window.reduce(0, +) / Double(window.count))
        }
    }

    private func segments(from series: [(day: Date, value: Double?)]) -> [Segment] {
        var result: [Segment] = []
        var current: [ChartPoint] = []
        for point in series {
            if let value = point.value {
                current.append(ChartPoint(day: point.day, value: value))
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
