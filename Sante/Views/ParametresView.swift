import SwiftUI
import UIKit
import UserNotifications

struct ParametresView: View {
    @EnvironmentObject private var health: HealthKitManager
    @EnvironmentObject private var settings: SettingsStore
    let alerts: AlertManager
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var sheet: ParametresSheet? = nil

    private enum ParametresSheet: Identifiable {
        case alerts, installation, health
        var id: String {
            switch self {
            case .alerts: return "alerts"
            case .installation: return "installation"
            case .health: return "health"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Paramètres")
                    .font(.title2.bold())
                    .foregroundStyle(Theme.text)
                    .padding(.top, 52)

                // Essentiel visible : surveillance + seuils en résumé,
                // réglages fins en pop-up.
                SectionTitle(text: "Alertes cœur", icon: "heart.fill", color: Theme.heart)
                Card(tint: Theme.heart) {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(isOn: $settings.alertsEnabled) {
                            HStack(spacing: 12) {
                                IconBadge(icon: "bell.badge.fill", color: Theme.heart)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Surveillance des alertes")
                                        .foregroundStyle(Theme.text)
                                    Text(settings.alertsEnabled
                                         ? "Jour et nuit, à la réception des données"
                                         : "Alertes coupées")
                                        .font(.caption).foregroundStyle(Theme.muted)
                                }
                            }
                        }
                        .tint(Theme.heart)
                        Text("Seuils : repos \(Int(settings.restingHighThreshold)) bpm · bas \(Int(settings.lowThreshold)) bpm · nuit \(Int(settings.nightAverageThreshold)) bpm")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                        Button { sheet = .alerts } label: {
                            HStack {
                                Text("Régler les seuils")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.accent)
                                Spacer()
                                DetailChevron()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                SectionTitle(text: "Notifications", icon: "bell.fill", color: Theme.energy)
                Card(tint: Theme.energy) {
                    VStack(alignment: .leading, spacing: 10) {
                        switch notificationStatus {
                        case .authorized, .provisional, .ephemeral:
                            Label("Notifications autorisées", systemImage: "bell.fill")
                                .foregroundStyle(Theme.recovery)
                        case .denied:
                            Label("Notifications refusées", systemImage: "bell.slash.fill")
                                .foregroundStyle(Theme.heart)
                            Text("Sans elles, les alertes cœur restent visibles dans l'app mais ne te préviennent pas.")
                                .font(.caption).foregroundStyle(Theme.muted)
                            Button("Ouvrir les Réglages iOS") { openSettings() }
                                .foregroundStyle(Theme.accent)
                        default:
                            Text("Autorise les notifications pour être prévenu en cas d'alerte cœur.")
                                .font(.subheadline).foregroundStyle(Theme.muted)
                            Button("Autoriser les notifications") {
                                Task {
                                    _ = await alerts.requestNotificationAuthorization()
                                    notificationStatus = await alerts.notificationStatus()
                                }
                            }
                            .foregroundStyle(Theme.accent)
                        }
                    }
                    .font(.subheadline)
                }

                // Installation : l'essentiel (signature 7 jours) visible,
                // le guide complet en pop-up.
                SectionTitle(text: "Installation sur iPhone", icon: "iphone", color: Theme.rem)
                Button { sheet = .installation } label: {
                    Card(tint: Theme.rem) {
                        HStack(spacing: 12) {
                            IconBadge(icon: "arrow.triangle.2.circlepath", color: Theme.rem, size: 40)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Signature à rafraîchir tous les 7 jours")
                                    .font(.headline).foregroundStyle(Theme.text)
                                    .multilineTextAlignment(.leading)
                                Text("Via AltStore, iPhone et ordinateur sur le même Wi-Fi. Touche pour le guide complet.")
                                    .font(.subheadline).foregroundStyle(Theme.muted)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            DetailChevron()
                        }
                    }
                }
                .buttonStyle(.plain)

                SectionTitle(text: "Apple Santé", icon: "heart.text.square.fill", color: Theme.recovery)
                Card(tint: Theme.recovery) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Sommeil et cœur lus directement sur ton iPhone. Aucune donnée ne quitte l'appareil.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 16) {
                            Button("Relire les données") {
                                Task { await health.load() }
                            }
                            Button { sheet = .health } label: {
                                HStack(spacing: 4) {
                                    Text("Détails et accès")
                                    DetailChevron()
                                }
                            }
                            Spacer()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                    }
                }

                Text("Santé — sommeil et cœur, sans activité. Scores calculés depuis tes vraies données, comparés à tes propres médianes, avec fourchette et fiabilité affichées.")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
        }
        .task { notificationStatus = await alerts.notificationStatus() }
        .sheet(item: $sheet) { item in
            switch item {
            case .alerts: alertsSheet
            case .installation: installationSheet
            case .health: healthSheet
            }
        }
    }

    // MARK: - Pop-ups

    private var alertsSheet: some View {
        DetailSheet(title: "Alertes cœur", subtitle: "Seuils de jour et de nuit",
                    icon: "heart.fill", color: Theme.heart, detents: [.large]) {
            Card(tint: Theme.heart) {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle("Surveillance des alertes", isOn: $settings.alertsEnabled)
                        .foregroundStyle(Theme.text)
                        .tint(Theme.heart)
                    Text("Le jour")
                        .font(.subheadline.bold()).foregroundStyle(Theme.muted)
                    thresholdRow("FC au repos haute",
                                 value: $settings.restingHighThreshold, range: 80...140)
                    thresholdRow("Fréquence basse",
                                 value: $settings.lowThreshold, range: 30...60)
                    Text("Pendant le sommeil")
                        .font(.subheadline.bold()).foregroundStyle(Theme.muted)
                    thresholdRow("Moyenne de nuit haute",
                                 value: $settings.nightAverageThreshold, range: 60...110)
                }
            }
            Text("Détection à la réception des données (ouverture de l'app ou nouvelles données Apple Santé), pas en temps réel seconde par seconde : le temps réel relève de l'Apple Watch elle-même. Une alerte anormale reste affichée en entier dans le Résumé, le Cœur et le Sommeil. Ce n'est pas un diagnostic médical.")
                .font(.caption).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var installationSheet: some View {
        DetailSheet(title: "Installation sur iPhone", subtitle: "Voie gratuite, sans Mac",
                    icon: "iphone", color: Theme.rem, detents: [.large]) {
            Card(tint: Theme.rem) {
                VStack(alignment: .leading, spacing: 14) {
                    installStep(1, "Compile l'app sur GitHub",
                                "Le dépôt compile l'app gratuitement et produit le fichier Sante-unsigned.ipa à télécharger.")
                    installStep(2, "Signe et installe avec AltStore",
                                "Sur ton ordinateur, AltStore signe l'app avec ton Apple ID gratuit puis l'installe sur ton iPhone.")
                    installStep(3, "Autorise Apple Santé au premier lancement",
                                "L'app demande elle-même l'accès au sommeil et au cœur : c'est elle qui lit tes données, directement sur l'iPhone.")
                    installStep(4, "Rafraîchis tous les 7 jours",
                                "La signature gratuite expire après 7 jours : ouvre AltStore avec l'iPhone et l'ordinateur sur le même Wi-Fi pour la renouveler. Maximum 3 apps signées ainsi en même temps.")
                }
            }
            Text("Si l'app refuse de s'ouvrir après une semaine, c'est presque toujours la signature expirée : un rafraîchissement AltStore suffit, tes réglages et ton historique Apple Santé ne sont pas perdus.")
                .font(.caption).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func installStep(_ number: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.subheadline.bold()).foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Theme.rem, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text(detail).font(.subheadline).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var healthSheet: some View {
        DetailSheet(title: "Apple Santé", subtitle: "Lecture directe sur l'iPhone",
                    icon: "heart.text.square.fill", color: Theme.recovery, detents: [.large]) {
            Card(tint: Theme.recovery) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("L'app lit, en lecture seule : le sommeil (phases, réveils), la fréquence cardiaque, la FC au repos, la variabilité (VFC), la SpO2, la respiration et la température au poignet quand elle est mesurée.")
                        .font(.subheadline).foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Aucune activité, à ta demande. Aucune donnée ne quitte l'appareil : pas de serveur, pas de compte, les scores sont calculés sur l'iPhone.")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Button("Gérer l'accès dans Réglages › Santé") { openSettings() }
                    Button("Relire les données maintenant") {
                        Task { await health.load() }
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Si un jour reste vide alors que tu as dormi avec ton appareil, vérifie dans Réglages › Santé › Accès aux données et appareils que Santé a bien accès au sommeil et au cœur.")
                .font(.caption).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func thresholdRow(_ label: String, value: Binding<Double>,
                              range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label).foregroundStyle(Theme.text)
            Spacer()
            Text("\(Int(value.wrappedValue)) bpm")
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.heart)
            Stepper("", value: value, in: range, step: 1)
                .labelsHidden()
        }
        .font(.subheadline)
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}
