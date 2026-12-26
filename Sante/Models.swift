import Foundation

/// Une nuit principale (la plus longue session se terminant ce jour-là).
/// Les siestes et sessions supplémentaires ne sont pas comptées ici.
struct Night: Identifiable, Equatable {
    var id: Date { day }
    let day: Date            // jour du réveil (début de journée)
    let start: Date          // coucher (début de la session)
    let end: Date            // réveil (fin de la session)
    let deep: TimeInterval
    let rem: TimeInterval
    let core: TimeInterval
    let awake: TimeInterval
    let awakenings: Int
    var hrAverage: Double? = nil
    var hrMin: Double? = nil
    var hrMax: Double? = nil

    var asleep: TimeInterval { deep + rem + core }
    var span: TimeInterval { end.timeIntervalSince(start) }
    var efficiency: Double { span > 0 ? asleep / span : 0 }
}

/// Mesures du cœur et constantes pour un jour donné. `nil` = non mesuré,
/// jamais remplacé par un zéro inventé.
struct DayMetrics: Equatable {
    let day: Date
    var restingHR: Double? = nil
    var hrv: Double? = nil          // ms (SDNN)
    var spo2: Double? = nil         // fraction 0...1
    var respiratoryRate: Double? = nil
    var wristTemp: Double? = nil    // °C, température au poignet pendant le sommeil
    var hrMin: Double? = nil
    var hrMax: Double? = nil
    var hrAverage: Double? = nil
}

/// Fiabilité d'un score, selon la profondeur d'historique et les signaux
/// réellement disponibles. Un score ne doit jamais paraître plus certain
/// que les données derrière.
enum Reliability: String {
    case insuffisante = "Historique insuffisant"
    case enConstruction = "Fiabilité en construction"
    case correcte = "Fiabilité correcte"
    case bonne = "Bonne fiabilité"
}

/// Un score avec sa fourchette prudente (`low...high`) et sa fiabilité
/// propre : l'affichage peut montrer l'incertitude au lieu d'un chiffre
/// faussement précis.
struct ScoreValue: Equatable {
    let value: Int
    let low: Int
    let high: Int
    let reliability: Reliability
}

/// Une composante du score de nuit. `score == nil` = pas de données pour
/// cette composante (jamais supposée excellente) ; son poids est alors
/// redistribué prudemment et le total ramené vers le neutre.
struct NightComponent: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let score: Int?
    let weight: Double   // poids nominal, 0...1
    let detail: String   // preuve chiffrée tirée des vraies données
}

/// Scores d'un jour. Un score `nil` n'est pas affiché : l'app explique
/// pourquoi (dans `factors` ou `missingReason`) plutôt que d'inventer
/// un chiffre.
struct Scores {
    var sleep: ScoreValue? = nil
    var recovery: ScoreValue? = nil
    var energy: ScoreValue? = nil      // réserve d'énergie, en %
    var stress: ScoreValue? = nil      // stress estimé
    var components: [NightComponent] = []
    var factors: [String] = []
    var missingReason: String? = nil
    var referenceNights: Int = 0
    var referenceDays: Int = 0
    /// Dette récente sur les 3 dernières nuits, en secondes :
    /// positive = dormi en moins que l'habitude d'avant ces nuits.
    var sleepDebt: TimeInterval? = nil
}

/// Un point de tendance journalier. `nil` = trou dans les données,
/// jamais un zéro : les courbes doivent montrer le trou.
struct TrendPoint: Identifiable {
    var id: Date { day }
    let day: Date
    let sleep: Double?
    let recovery: Double?
    let stress: Double?
    let restingHR: Double?
}

struct Advice: Identifiable {
    var id: String { title }
    let title: String
    let detail: String   // preuve chiffrée tirée des vraies données
}

enum Fmt {
    static func duration(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        if h == 0 { return "\(m) min" }
        return m == 0 ? "\(h) h" : "\(h) h \(String(format: "%02d", m))"
    }

    static func signedDuration(_ seconds: TimeInterval) -> String {
        let sign = seconds < 0 ? "−" : "+"
        return sign + duration(abs(seconds))
    }

    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "H'h'mm"
        return f.string(from: date)
    }

    static func dayTitle(_ date: Date) -> String {
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        if cal.isDateInToday(date) {
            f.dateFormat = "d MMM"
            return "Aujourd'hui, \(f.string(from: date))"
        }
        if cal.isDateInYesterday(date) {
            f.dateFormat = "d MMM"
            return "Hier, \(f.string(from: date))"
        }
        f.dateFormat = "EEEE d MMM"
        return f.string(from: date).capitalized
    }

    static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded())) %"
    }

    static func bpm(_ value: Double) -> String {
        "\(Int(value.rounded())) bpm"
    }

    /// Écart signé, ex. « +5 » / « −3 » (vrai signe moins).
    static func signedInt(_ value: Double) -> String {
        (value >= 0 ? "+" : "−") + String(format: "%.0f", abs(value))
    }
}

func median(_ values: [Double]) -> Double? {
    guard !values.isEmpty else { return nil }
    let sorted = values.sorted()
    let mid = sorted.count / 2
    if sorted.count % 2 == 0 {
        return (sorted[mid - 1] + sorted[mid]) / 2
    }
    return sorted[mid]
}
