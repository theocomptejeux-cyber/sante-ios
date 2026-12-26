import SwiftUI

/// Premier lancement : l'app demande elle-même l'autorisation Apple Santé.
/// Aucune donnée ne quitte l'iPhone.
struct OnboardingView: View {
    @EnvironmentObject private var health: HealthKitManager
    @EnvironmentObject private var settings: SettingsStore
    let alerts: AlertManager
    @State private var asking = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            ZStack {
                Circle().stroke(Theme.energy.opacity(0.9), lineWidth: 10)
                    .frame(width: 150, height: 150)
                Circle().stroke(Theme.recovery.opacity(0.9), lineWidth: 10)
                    .frame(width: 112, height: 112)
                Circle().stroke(Theme.sleep.opacity(0.9), lineWidth: 10)
                    .frame(width: 74, height: 74)
                Image(systemName: "heart.fill")
                    .foregroundStyle(Theme.heart)
                    .font(.title3)
            }
            Text("Santé")
                .font(.largeTitle.bold())
                .foregroundStyle(Theme.text)
            Text("Ton sommeil et ton cœur, directement depuis Apple Santé. L'app lit tes données sur ton iPhone, elle ne les envoie nulle part : pas de compte, pas de serveur.")
                .font(.body)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            VStack(alignment: .leading, spacing: 10) {
                Label("Sommeil : phases, durée, efficacité", systemImage: "moon.fill")
                Label("Cœur : FC au repos, variabilité, SpO2, respiration", systemImage: "waveform.path.ecg")
                Label("Lecture seule, révocable à tout moment dans Réglages", systemImage: "lock.fill")
            }
            .font(.subheadline)
            .foregroundStyle(Theme.text)

            if let error = health.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Theme.stress)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Button {
                asking = true
                Task {
                    await health.requestAuthorization()
                    _ = await alerts.requestNotificationAuthorization()
                    alerts.check(nights: health.nights, days: health.days, settings: settings)
                    settings.hasAskedHealthKit = true
                    asking = false
                }
            } label: {
                if asking {
                    ProgressView().tint(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                } else {
                    Text("Autoriser Apple Santé")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
            }
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 16))
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .disabled(asking)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }
}
