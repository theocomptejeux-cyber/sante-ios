import SwiftUI

/// Design Bevel sombre retravaillé : fond nuit profond à halos discrets,
/// cartes en profondeur, une identité couleur par mesure.
/// Récupération vert · Sommeil violet · Stress orange · Énergie ambre ·
/// Cœur corail · Accent (catégories) rose.
enum Theme {
    static let background = Color(red: 0.03, green: 0.04, blue: 0.08)
    static let cardTop = Color(red: 0.13, green: 0.14, blue: 0.20)
    static let cardBottom = Color(red: 0.08, green: 0.09, blue: 0.14)
    static let card = Color(red: 0.11, green: 0.12, blue: 0.17)
    static let cardStroke = Color.white.opacity(0.09)
    static let text = Color.white
    static let muted = Color.white.opacity(0.58)
    static let faint = Color.white.opacity(0.38)

    static let sleep = Color(red: 0.62, green: 0.50, blue: 1.00)      // violet
    static let recovery = Color(red: 0.24, green: 0.85, blue: 0.55)   // vert
    static let energy = Color(red: 1.00, green: 0.72, blue: 0.22)     // ambre
    static let stress = Color(red: 1.00, green: 0.55, blue: 0.20)     // orange (plus rouge)
    static let heart = Color(red: 1.00, green: 0.38, blue: 0.48)      // corail
    static let accent = Color(red: 1.00, green: 0.35, blue: 0.55)     // rose, onglet actif

    static let rem = Color(red: 0.45, green: 0.75, blue: 1.00)
    static let core = Color(red: 0.35, green: 0.52, blue: 0.95)
    static let awake = Color.white.opacity(0.38)
}

/// Les quatre scores, avec leur couleur et leur mention.
/// Le stress est inversé : bas = bien.
enum ScoreKind {
    case energy, recovery, sleep, stress

    var title: String {
        switch self {
        case .energy: return "Réserve d'énergie"
        case .recovery: return "Récupération"
        case .sleep: return "Sommeil"
        case .stress: return "Stress estimé"
        }
    }
    var shortTitle: String {
        switch self {
        case .energy: return "Énergie"
        case .recovery: return "Récupération"
        case .sleep: return "Sommeil"
        case .stress: return "Stress"
        }
    }
    var color: Color {
        switch self {
        case .energy: return Theme.energy
        case .recovery: return Theme.recovery
        case .sleep: return Theme.sleep
        case .stress: return Theme.stress
        }
    }
    var icon: String {
        switch self {
        case .energy: return "bolt.fill"
        case .recovery: return "leaf.fill"
        case .sleep: return "moon.fill"
        case .stress: return "waveform.path.ecg"
        }
    }
    var suffix: String { self == .energy ? " %" : "" }
    /// Vrai quand une baisse est une bonne nouvelle (stress).
    var inverted: Bool { self == .stress }

    func mention(for value: Int?) -> String? {
        guard let value else { return nil }
        if self == .stress {
            switch value {
            case ..<30: return "Bas"
            case ..<55: return "Modéré"
            case ..<75: return "Élevé"
            default: return "Très élevé"
            }
        }
        switch value {
        case ..<40: return "Bas"
        case ..<60: return "Moyen"
        case ..<75: return "Bon"
        case ..<90: return "Très bon"
        default: return "Excellent"
        }
    }
}

/// Fond nuit profond, halos colorés très discrets derrière les cartes.
struct BackgroundView: View {
    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.sleep.opacity(0.16), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 420)
            RadialGradient(colors: [Theme.heart.opacity(0.10), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 380)
            RadialGradient(colors: [Theme.recovery.opacity(0.07), .clear],
                           center: .bottom, startRadius: 0, endRadius: 460)
        }
        .ignoresSafeArea()
    }
}

/// Carte en profondeur : dégradé subtil, liseré, coins généreux,
/// teinte optionnelle de la mesure qu'elle présente.
struct Card<Content: View>: View {
    var tint: Color? = nil
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(LinearGradient(colors: [Theme.cardTop, Theme.cardBottom],
                                             startPoint: .top, endPoint: .bottom))
                    if let tint {
                        RoundedRectangle(cornerRadius: 24)
                            .fill(LinearGradient(colors: [tint.opacity(0.14), .clear],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Theme.cardStroke))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }
}

/// Pastille d'icône teintée aux couleurs de la mesure.
struct IconBadge: View {
    let icon: String
    let color: Color
    var size: CGFloat = 34
    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: size * 0.32))
            .overlay(RoundedRectangle(cornerRadius: size * 0.32).stroke(color.opacity(0.25)))
    }
}

/// Anneau de score. Chiffre centré au cordeau dans l'anneau ;
/// mention (« Très bon », « Bas »…) sous l'anneau, jamais collée.
/// `value` nil = anneau vide avec « — », jamais un faux 0.
struct ScoreRing: View {
    let title: String
    let value: Int?
    let color: Color
    var size: CGFloat = 92
    var suffix: String = ""
    var mention: String? = nil

    var body: some View {
        let lineWidth = max(7, size * 0.095)
        VStack(spacing: 0) {
            ZStack(alignment: .center) {
                Circle().stroke(Color.white.opacity(0.10), lineWidth: lineWidth)
                if let value {
                    Circle()
                        .trim(from: 0, to: min(max(Double(value) / 100, 0), 1))
                        .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: color.opacity(0.45), radius: 6)
                }
                Text(value.map { "\($0)\(suffix)" } ?? "—")
                    .font(.system(size: size * 0.30, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: size, height: size)
            if let mention {
                Text(mention)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(color.opacity(0.15), in: Capsule())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.top, 10)
            }
            if !title.isEmpty {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.top, mention == nil ? 10 : 6)
            }
        }
    }
}

/// Pilule de variation vs le jour précédent (« stable », « +9 », « −6 »).
/// Teinte sémantique : vert si ça va dans le bon sens, orange sinon.
struct DeltaPill: View {
    let label: String?
    var inverted: Bool = false
    var suffix: String = ""

    var body: some View {
        let color = tint
        Text(label.map { $0 + suffix } ?? "sans comparaison")
            .font(.caption.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.16), in: Capsule())
            .lineLimit(1)
    }

    private var tint: Color {
        guard let label, label != "stable" else { return Theme.muted }
        let rising = label.hasPrefix("+")
        let good = inverted ? !rising : rising
        return good ? Theme.recovery : Theme.stress
    }
}

/// Fiabilité affichée telle quelle, jamais masquée.
struct ReliabilityBadge: View {
    let reliability: Reliability
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.caption2.weight(.bold))
            Text(reliability.rawValue).font(.caption.weight(.semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(color.opacity(0.15), in: Capsule())
    }
    private var color: Color {
        switch reliability {
        case .insuffisante: return Theme.muted
        case .enConstruction: return Theme.energy
        case .correcte: return Theme.rem
        case .bonne: return Theme.recovery
        }
    }
    private var icon: String {
        switch reliability {
        case .insuffisante: return "hourglass"
        case .enConstruction: return "hammer.fill"
        case .correcte, .bonne: return "checkmark.seal.fill"
        }
    }
}

/// Alerte cœur anormale : toujours affichée en entier, jamais repliée.
struct AlertBanner: View {
    let title: String
    let message: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconBadge(icon: "heart.fill", color: Theme.heart, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).foregroundStyle(Theme.text)
                Text(message).font(.subheadline).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.heart.opacity(0.14), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Theme.heart.opacity(0.45)))
    }
}

struct SectionTitle: View {
    let text: String
    var icon: String? = nil
    var color: Color = Theme.muted
    var body: some View {
        HStack(spacing: 8) {
            if let icon { IconBadge(icon: icon, color: color, size: 28) }
            Text(text).font(.headline).foregroundStyle(Theme.text)
            Spacer()
        }
    }
}

/// Petit chevron « touche pour le détail ».
struct DetailChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.caption.weight(.bold))
            .foregroundStyle(Theme.faint)
    }
}

struct EmptyDayView: View {
    let message: String
    var body: some View {
        Card(tint: Theme.sleep) {
            VStack(spacing: 10) {
                IconBadge(icon: "moon.zzz.fill", color: Theme.sleep, size: 44)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
    }
}

/// Coquille commune des pop-ups (feuilles modales) : en-tête teinté,
/// fond nuit, contenu défilant.
struct DetailSheet<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    let icon: String
    let color: Color
    var detents: Set<PresentationDetent> = [.medium, .large]
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    IconBadge(icon: icon, color: color, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.title3.bold()).foregroundStyle(Theme.text)
                        if let subtitle {
                            Text(subtitle).font(.subheadline).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                }
                content
            }
            .padding(20)
            .padding(.bottom, 24)
        }
        .background(BackgroundView())
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
    }
}

/// Détail d'un score en pop-up : valeur, fourchette, fiabilité, facteurs.
/// Score nil = état honnête + raison, aucun chiffre inventé.
struct ScoreDetailView: View {
    let kind: ScoreKind
    let score: ScoreValue?
    let explanation: String
    var factors: [String] = []
    var missingReason: String? = nil
    var referenceText: String? = nil

    var body: some View {
        DetailSheet(title: kind.title, icon: kind.icon, color: kind.color) {
            if let score {
                Card(tint: kind.color) {
                    VStack(spacing: 14) {
                        ScoreRing(title: "", value: score.value, color: kind.color,
                                  size: 128, suffix: kind.suffix,
                                  mention: kind.mention(for: score.value))
                        rangeBar(score)
                        ReliabilityBadge(reliability: score.reliability)
                        if let referenceText {
                            Text(referenceText).font(.caption).foregroundStyle(Theme.muted)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                EmptyDayView(message: missingReason
                    ?? "Pas encore calculable : il faut davantage de nuits et de jours de référence. Aucun chiffre n'est inventé en attendant.")
            }
            Text(explanation)
                .font(.subheadline).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if !factors.isEmpty {
                SectionTitle(text: "Ce qui a compté", icon: "list.bullet", color: kind.color)
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(factors, id: \.self) { factor in
                            HStack(alignment: .top, spacing: 8) {
                                Circle().fill(kind.color).frame(width: 6, height: 6).padding(.top, 6)
                                Text(factor).font(.subheadline).foregroundStyle(Theme.text)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }

    /// Fourchette plausible (low–high) avec le score au centre.
    private func rangeBar(_ score: ScoreValue) -> some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.10)).frame(height: 8)
                    Capsule().fill(kind.color.opacity(0.45))
                        .frame(width: max(10, width * CGFloat(score.high - score.low) / 100), height: 8)
                        .offset(x: width * CGFloat(score.low) / 100)
                    Circle().fill(kind.color)
                        .frame(width: 14, height: 14)
                        .offset(x: width * CGFloat(score.value) / 100 - 7)
                }
                .frame(height: 14)
            }
            .frame(height: 14)
            .padding(.horizontal, 8)
            Text("Fourchette plausible : \(score.low)\(kind.suffix) – \(score.high)\(kind.suffix)")
                .font(.caption).foregroundStyle(Theme.muted)
        }
    }
}

/// Une composante de la nuit : barre, poids, détail chiffré.
struct ComponentBar: View {
    let component: NightComponent
    var color: Color = Theme.sleep
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(component.name).font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Text("poids \(Int((component.weight <= 1 ? component.weight * 100 : component.weight).rounded())) %")
                    .font(.caption).foregroundStyle(Theme.faint)
                Spacer()
                Text(component.score.map { "\($0)" } ?? "—")
                    .font(.body.weight(.bold)).foregroundStyle(color)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.10)).frame(height: 8)
                    if let score = component.score {
                        Capsule().fill(color)
                            .frame(width: max(8, geo.size.width * CGFloat(score) / 100), height: 8)
                    }
                }
            }
            .frame(height: 8)
            Text(component.detail).font(.caption).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
