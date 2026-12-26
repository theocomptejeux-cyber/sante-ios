import SwiftUI
import WidgetKit

// MARK: - Widgets Santé
//
// Trois widgets simples au choix sur l'écran d'accueil, dans l'esprit de
// l'app Muse : un grand chiffre et 2-3 faits essentiels, sans anneaux,
// jauges ni graphiques. Fond nuit sombre façon Bevel, couleurs assorties
// à l'app (énergie ambre, récupération vert, sommeil violet, stress
// orange, cœur corail), date des données toujours visible.
//
// Les widgets ne lisent pas HealthKit : l'app écrit un snapshot dans
// l'App Group partagé (group.com.theo.sante, UserDefaults) et un seul
// provider le relit pour les trois widgets.
//
// ATTENTION : les `kind` ci-dessous (SanteResume, SanteNuit, SanteCoeur)
// identifient les widgets déjà posés sur l'écran d'accueil. Changer un
// kind réinitialise les widgets correspondants déjà posés (ils
// disparaissent ou reviennent en configuration par défaut) : ne pas les
// renommer une fois l'app installée.

// MARK: - Snapshot lu dans l'App Group

/// Valeurs du jour telles qu'écrites par l'app. Tout est optionnel :
/// une valeur absente s'affiche « — », jamais un faux 0.
struct SanteSnapshot {
    var hasSnapshot = false

    var energy: Int?        // % (ambre)
    var recovery: Int?      // score (vert)
    var sleepScore: Int?    // score (violet)
    var stress: Int?        // score estimé (orange)

    var nightDuration: TimeInterval?
    var nightStart: Date?
    var nightEnd: Date?
    var dataDay: Date?

    var sleepHR: Double?    // FC moyenne de la nuit (bpm)
    var sleepHRMin: Double? // FC minimale de la nuit (bpm)
    var restingHR: Double?  // FC au repos (bpm)
    var hrv: Double?        // variabilité cardiaque (ms)

    var sleepEfficiency: Double? // ancien snapshot uniquement (0...1)
    var heartAnomaly = false     // anomalie cœur de nuit, signalée en rouge

    /// Date à afficher : le jour des données, sinon la fin (ou le début)
    /// de la nuit.
    var displayDate: Date? { dataDay ?? nightEnd ?? nightStart }

    /// Exemple pour le placeholder et l'aperçu de la galerie de widgets
    /// (jamais affiché comme de vraies données sur l'écran d'accueil).
    static var sample: SanteSnapshot {
        let end = Calendar.current.date(bySettingHour: 7, minute: 12, second: 0, of: Date()) ?? Date()
        var snapshot = SanteSnapshot()
        snapshot.hasSnapshot = true
        snapshot.energy = 72
        snapshot.recovery = 81
        snapshot.sleepScore = 84
        snapshot.stress = 28
        snapshot.nightDuration = 7 * 3600 + 24 * 60
        snapshot.nightStart = end.addingTimeInterval(-(7 * 3600 + 41 * 60))
        snapshot.nightEnd = end
        snapshot.dataDay = Date()
        snapshot.sleepHR = 58
        snapshot.sleepHRMin = 49
        snapshot.restingHR = 57
        snapshot.hrv = 64
        return snapshot
    }
}

enum SanteSnapshotReader {
    private static let appGroup = "group.com.theo.sante"

    /// Clés garanties par l'app. Convention : score ou mesure absente
    /// = -1 (ou clé manquante), timestamps en secondes depuis 1970.
    private static let guaranteedKeys = [
        "energy", "recovery", "sleepScore", "stress",
        "nightDurationSec", "nightStart", "nightEnd", "dataDay",
        "sleepHR", "sleepHRMin", "restingHR", "hrv", "heartAnomaly",
    ]

    /// Dictionnaires possibles du snapshot, du moins prioritaire au plus
    /// prioritaire. Les clés au niveau racine des UserDefaults de
    /// l'App Group priment sur tout le reste.
    private static let dictionaryKeys = [
        "lastNightSnapshot", "snapshot", "healthSnapshot",
        "santeSnapshot", "dailySnapshot",
    ]

    static func read() -> SanteSnapshot {
        guard let defaults = UserDefaults(suiteName: appGroup) else {
            return SanteSnapshot()
        }

        var merged: [String: Any] = [:]
        for key in dictionaryKeys {
            if let dictionary = defaults.dictionary(forKey: key) {
                for (name, value) in dictionary { merged[name] = value }
            }
        }
        for key in guaranteedKeys {
            if let value = defaults.object(forKey: key) { merged[key] = value }
        }

        // Ancien format (widget « dernière nuit » d'origine) : day,
        // duration, efficiency, hrAverage. On ne s'en sert qu'en repli,
        // quand aucun snapshot au nouveau format n'est présent, pour ne
        // jamais mélanger des valeurs périmées aux données du jour.
        let newFormatKeys = [
            "recovery", "stress", "nightDurationSec", "nightStart",
            "nightEnd", "dataDay", "sleepHR", "sleepHRMin",
            "restingHR", "hrv", "heartAnomaly",
        ]
        let hasNewFormat = newFormatKeys.contains { merged[$0] != nil }
        let oldKeys = ["day", "duration", "efficiency", "hrAverage"]
        let hasOldFormat = oldKeys.contains { merged[$0] != nil }

        var snapshot = SanteSnapshot()
        snapshot.hasSnapshot = hasNewFormat || hasOldFormat
            || merged["energy"] != nil || merged["sleepScore"] != nil
        guard snapshot.hasSnapshot else { return snapshot }

        snapshot.energy = score(merged, "energy")
        snapshot.recovery = score(merged, "recovery")
        snapshot.sleepScore = score(merged, "sleepScore")
        snapshot.stress = score(merged, "stress")

        snapshot.nightDuration = positive(merged, "nightDurationSec")
        snapshot.nightStart = timestamp(merged, "nightStart")
        snapshot.nightEnd = timestamp(merged, "nightEnd")
        snapshot.dataDay = timestamp(merged, "dataDay")

        snapshot.sleepHR = positive(merged, "sleepHR")
        snapshot.sleepHRMin = positive(merged, "sleepHRMin")
        snapshot.restingHR = positive(merged, "restingHR")
        snapshot.hrv = positive(merged, "hrv")
        if let flag = merged["heartAnomaly"] as? Bool {
            snapshot.heartAnomaly = flag
        } else if let flag = merged["heartAnomaly"] as? NSNumber {
            snapshot.heartAnomaly = flag.boolValue
        }

        if !hasNewFormat {
            snapshot.nightDuration = snapshot.nightDuration ?? positive(merged, "duration")
            snapshot.dataDay = snapshot.dataDay ?? timestamp(merged, "day")
            snapshot.sleepHR = snapshot.sleepHR ?? positive(merged, "hrAverage")
            if let efficiency = number(merged, "efficiency"), efficiency > 0, efficiency <= 1 {
                snapshot.sleepEfficiency = efficiency
            }
        }
        return snapshot
    }

    private static func number(_ values: [String: Any], _ key: String) -> Double? {
        if let number = values[key] as? NSNumber { return number.doubleValue }
        if let double = values[key] as? Double { return double }
        if let int = values[key] as? Int { return Double(int) }
        return nil
    }

    /// Score 0...100 ; -1 (ou toute valeur négative) = absent.
    private static func score(_ values: [String: Any], _ key: String) -> Int? {
        guard let value = number(values, key), value >= 0 else { return nil }
        return min(100, Int(value.rounded()))
    }

    /// Mesure strictement positive ; -1 ou 0 = absent.
    private static func positive(_ values: [String: Any], _ key: String) -> Double? {
        guard let value = number(values, key), value > 0 else { return nil }
        return value
    }

    private static func timestamp(_ values: [String: Any], _ key: String) -> Date? {
        // Seuil bas pour écarter -1, 0 et autres valeurs sentinelles.
        guard let value = number(values, key), value > 1_000_000_000 else { return nil }
        return Date(timeIntervalSince1970: value)
    }
}

// MARK: - Provider unique pour les trois widgets

struct SanteEntry: TimelineEntry {
    let date: Date
    let snapshot: SanteSnapshot
}

struct SanteProvider: TimelineProvider {
    func placeholder(in context: Context) -> SanteEntry {
        SanteEntry(date: Date(), snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (SanteEntry) -> Void) {
        let snapshot = SanteSnapshotReader.read()
        // Dans la galerie, un exemple aide à choisir ; sur l'écran
        // d'accueil, sans snapshot, l'état reste honnête.
        if context.isPreview && !snapshot.hasSnapshot {
            completion(SanteEntry(date: Date(), snapshot: .sample))
        } else {
            completion(SanteEntry(date: Date(), snapshot: snapshot))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SanteEntry>) -> Void) {
        // L'app demande un rechargement après chaque synchronisation ;
        // ce filet horaire couvre les changements de jour.
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
        let entry = SanteEntry(date: Date(), snapshot: SanteSnapshotReader.read())
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - Contenu d'un widget

private enum SanteWidgetKind {
    case resume, nuit, coeur

    var title: String {
        switch self {
        case .resume: return "Résumé du jour"
        case .nuit: return "Dernière nuit"
        case .coeur: return "Cœur"
        }
    }

    /// Titre court pour le petit format, où l'en-tête partage la ligne
    /// avec la date des données.
    var shortTitle: String {
        switch self {
        case .resume: return "Résumé"
        case .nuit: return "Nuit"
        case .coeur: return "Cœur"
        }
    }

    var icon: String {
        switch self {
        case .resume: return "sun.max.fill"
        case .nuit: return "moon.fill"
        case .coeur: return "heart.fill"
        }
    }
}

private struct SanteFact {
    let label: String
    let value: String
    let color: Color
}

private struct SanteContent {
    let accent: Color
    let bigValue: String
    let bigSuffix: String
    let bigLabel: String
    /// Faits essentiels : 2 en petit, 3 en moyen et grand.
    let facts: [SanteFact]
    /// Une ligne de faits en plus, uniquement en grand format.
    let extraFact: SanteFact?
    let heartAnomaly: Bool
}

private enum SantePalette {
    static let energy = Color(red: 1.0, green: 0.72, blue: 0.25)   // ambre
    static let recovery = Color(red: 0.35, green: 0.85, blue: 0.55) // vert
    static let sleep = Color(red: 0.62, green: 0.52, blue: 1.0)    // violet
    static let stress = Color(red: 1.0, green: 0.50, blue: 0.20)    // orange
    static let heart = Color(red: 1.0, green: 0.42, blue: 0.45)     // corail
    static let alert = Color(red: 1.0, green: 0.32, blue: 0.32)     // rouge
    static let muted = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.35)
}

private enum SanteFormat {
    static func score(_ value: Int?) -> String {
        value.map(String.init) ?? "—"
    }

    static func bpm(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded())) bpm" } ?? "—"
    }

    static func milliseconds(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded())) ms" } ?? "—"
    }

    static func duration(_ seconds: TimeInterval?) -> String {
        guard let seconds else { return "—" }
        let totalMinutes = Int((seconds / 60).rounded())
        if totalMinutes < 60 { return "\(totalMinutes) min" }
        return "\(totalMinutes / 60) h \(String(format: "%02d", totalMinutes % 60))"
    }

    static func timeRange(start: Date?, end: Date?) -> String {
        guard let start, let end else { return "—" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "HH:mm"
        return "\(formatter.string(from: start)) → \(formatter.string(from: end))"
    }

    /// « Aujourd'hui », « Hier », sinon « 17 déc. » (année si besoin).
    static func day(_ date: Date?) -> String? {
        guard let date else { return nil }
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Aujourd'hui" }
        if calendar.isDateInYesterday(date) { return "Hier" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = calendar.component(.year, from: date)
            == calendar.component(.year, from: Date()) ? "d MMM" : "d MMM yyyy"
        return formatter.string(from: date)
    }

    /// « Données du 17 décembre », pour le pied du grand format.
    static func fullDay(_ date: Date?) -> String? {
        guard let date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "d MMMM"
        return "Données du \(formatter.string(from: date))"
    }
}

private extension SanteSnapshot {
    func content(for kind: SanteWidgetKind) -> SanteContent {
        switch kind {
        case .resume:
            return SanteContent(
                accent: SantePalette.energy,
                bigValue: SanteFormat.score(energy),
                bigSuffix: energy == nil ? "" : "%",
                bigLabel: "Énergie",
                facts: [
                    SanteFact(label: "Récupération",
                              value: SanteFormat.score(recovery),
                              color: SantePalette.recovery),
                    SanteFact(label: "Sommeil",
                              value: SanteFormat.score(sleepScore),
                              color: SantePalette.sleep),
                    SanteFact(label: "Stress estimé",
                              value: SanteFormat.score(stress),
                              color: SantePalette.stress),
                ],
                extraFact: SanteFact(label: "Dernière nuit",
                                     value: SanteFormat.duration(nightDuration),
                                     color: SantePalette.sleep),
                heartAnomaly: heartAnomaly)
        case .nuit:
            // En grand : l'efficacité si l'ancien snapshot la fournit,
            // sinon la FC minimale de la nuit.
            let extra: SanteFact
            if let sleepEfficiency {
                extra = SanteFact(
                    label: "Efficacité",
                    value: "\(Int((sleepEfficiency * 100).rounded())) %",
                    color: SantePalette.sleep)
            } else {
                extra = SanteFact(label: "Cœur nuit min.",
                                  value: SanteFormat.bpm(sleepHRMin),
                                  color: SantePalette.heart)
            }
            return SanteContent(
                accent: SantePalette.sleep,
                bigValue: SanteFormat.duration(nightDuration),
                bigSuffix: "",
                bigLabel: "Sommeil",
                facts: [
                    SanteFact(label: "Score",
                              value: SanteFormat.score(sleepScore),
                              color: SantePalette.sleep),
                    SanteFact(label: "Horaires",
                              value: SanteFormat.timeRange(start: nightStart, end: nightEnd),
                              color: SantePalette.faint),
                    SanteFact(label: "Cœur nuit",
                              value: SanteFormat.bpm(sleepHR),
                              color: SantePalette.heart),
                ],
                extraFact: extra,
                heartAnomaly: heartAnomaly)
        case .coeur:
            return SanteContent(
                accent: SantePalette.heart,
                bigValue: restingHR.map { String(Int($0.rounded())) } ?? "—",
                bigSuffix: restingHR == nil ? "" : "bpm",
                bigLabel: "FC au repos",
                facts: [
                    SanteFact(label: "Variabilité",
                              value: SanteFormat.milliseconds(hrv),
                              color: SantePalette.heart),
                    SanteFact(label: "Cœur nuit",
                              value: SanteFormat.bpm(sleepHR),
                              color: SantePalette.heart),
                    SanteFact(label: "Min. nuit",
                              value: SanteFormat.bpm(sleepHRMin),
                              color: SantePalette.heart),
                ],
                extraFact: SanteFact(label: "Récupération",
                                     value: SanteFormat.score(recovery),
                                     color: SantePalette.recovery),
                heartAnomaly: heartAnomaly)
        }
    }
}

// MARK: - Vue commune, dosée par famille

private struct SanteWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let kind: SanteWidgetKind
    let entry: SanteEntry

    var body: some View {
        Group {
            if entry.snapshot.hasSnapshot {
                contentView(entry.snapshot.content(for: kind))
            } else {
                emptyView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(for: .widget) {
            // Nuit sombre façon Bevel : indigo profond vers le noir.
            LinearGradient(
                colors: [
                    Color(red: 0.07, green: 0.08, blue: 0.14),
                    Color(red: 0.03, green: 0.03, blue: 0.06),
                ],
                startPoint: .top,
                endPoint: .bottom)
        }
    }

    // MARK: État sans données

    private var emptyView: some View {
        VStack(alignment: .leading, spacing: 6) {
            header(dateText: nil)
            Spacer(minLength: 4)
            Image(systemName: kind.icon)
                .font(.title3)
                .foregroundStyle(SantePalette.faint)
            Text("Ouvre Santé pour synchroniser")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
            Text("Tes chiffres apparaîtront ici.")
                .font(.caption)
                .foregroundStyle(SantePalette.muted)
            Spacer(minLength: 0)
        }
    }

    // MARK: État avec données

    @ViewBuilder
    private func contentView(_ content: SanteContent) -> some View {
        switch family {
        case .systemMedium:
            mediumView(content)
        case .systemLarge:
            largeView(content)
        default:
            smallView(content)
        }
    }

    private func smallView(_ content: SanteContent) -> some View {
        // Grand chiffre + 2 faits (1 seul si l'alerte cœur prend la place).
        let factCount = content.heartAnomaly ? 1 : 2
        return VStack(alignment: .leading, spacing: 4) {
            header(dateText: SanteFormat.day(entry.snapshot.displayDate) ?? "Sans date")
            Spacer(minLength: 2)
            bigNumber(content, size: kind == .nuit ? 32 : 42)
            bigLabel(content)
            Spacer(minLength: 2)
            ForEach(Array(content.facts.prefix(factCount).enumerated()), id: \.offset) { _, fact in
                factRow(fact, fontSize: 12)
            }
            if content.heartAnomaly { alertRow(fontSize: 11) }
        }
    }

    private func mediumView(_ content: SanteContent) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            header(dateText: SanteFormat.day(entry.snapshot.displayDate) ?? "Sans date")
            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    bigNumber(content, size: kind == .nuit ? 38 : 50)
                    bigLabel(content)
                }
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(Array(content.facts.enumerated()), id: \.offset) { _, fact in
                        factRow(fact, fontSize: 13)
                    }
                    if content.heartAnomaly { alertRow(fontSize: 12) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func largeView(_ content: SanteContent) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header(dateText: SanteFormat.day(entry.snapshot.displayDate) ?? "Sans date")
            Spacer(minLength: 4)
            bigNumber(content, size: kind == .nuit ? 54 : 66)
            bigLabel(content)
            Spacer(minLength: 4)
            Divider().overlay(Color.white.opacity(0.08))
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(content.facts.enumerated()), id: \.offset) { _, fact in
                    factRow(fact, fontSize: 15)
                        .padding(.vertical, 5)
                }
                if let extraFact = content.extraFact {
                    factRow(extraFact, fontSize: 15)
                        .padding(.vertical, 5)
                }
                if content.heartAnomaly {
                    alertRow(fontSize: 13)
                        .padding(.vertical, 5)
                }
            }
            Spacer(minLength: 4)
            if let fullDay = SanteFormat.fullDay(entry.snapshot.displayDate) {
                Text(fullDay)
                    .font(.caption)
                    .foregroundStyle(SantePalette.faint)
            }
        }
    }

    // MARK: Éléments

    private func header(dateText: String?) -> some View {
        HStack(spacing: 5) {
            Image(systemName: kind.icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(headerAccent)
            Text(family == .systemSmall ? kind.shortTitle : kind.title)
                .font(.system(size: 11, weight: .bold))
                .textCase(.uppercase)
                .foregroundStyle(SantePalette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            if let dateText {
                Text(dateText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(SantePalette.faint)
                    .lineLimit(1)
            }
        }
    }

    private var headerAccent: Color {
        switch kind {
        case .resume: return SantePalette.energy
        case .nuit: return SantePalette.sleep
        case .coeur: return SantePalette.heart
        }
    }

    private func bigNumber(_ content: SanteContent, size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(content.bigValue)
                .font(.system(size: size, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(content.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if !content.bigSuffix.isEmpty {
                Text(content.bigSuffix)
                    .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                    .foregroundStyle(content.accent.opacity(0.75))
            }
        }
    }

    private func bigLabel(_ content: SanteContent) -> some View {
        Text(content.bigLabel)
            .font(.caption.weight(.semibold))
            .foregroundStyle(SantePalette.muted)
    }

    private func factRow(_ fact: SanteFact, fontSize: CGFloat) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(fact.color)
                .frame(width: 6, height: 6)
            Text(fact.label)
                .font(.system(size: fontSize))
                .foregroundStyle(SantePalette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 6)
            Text(fact.value)
                .font(.system(size: fontSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func alertRow(fontSize: CGFloat) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: fontSize))
            Text("Anomalie cœur de nuit")
                .font(.system(size: fontSize, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .foregroundStyle(SantePalette.alert)
    }
}

// MARK: - Les trois widgets

struct SanteResumeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SanteResume", provider: SanteProvider()) { entry in
            SanteWidgetView(kind: .resume, entry: entry)
        }
        .configurationDisplayName("Résumé du jour")
        .description("Énergie, récupération, sommeil et stress du jour, en un coup d'œil.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct SanteNuitWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SanteNuit", provider: SanteProvider()) { entry in
            SanteWidgetView(kind: .nuit, entry: entry)
        }
        .configurationDisplayName("Dernière nuit")
        .description("Durée, score, horaires et cœur de ta dernière nuit.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct SanteCoeurWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SanteCoeur", provider: SanteProvider()) { entry in
            SanteWidgetView(kind: .coeur, entry: entry)
        }
        .configurationDisplayName("Cœur")
        .description("Fréquence au repos, variabilité et cœur de la nuit.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct SanteWidgetBundle: WidgetBundle {
    var body: some Widget {
        SanteResumeWidget()
        SanteNuitWidget()
        SanteCoeurWidget()
    }
}
