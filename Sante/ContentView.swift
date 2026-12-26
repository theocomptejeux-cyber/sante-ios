import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var health: HealthKitManager
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.scenePhase) private var scenePhase
    let alerts: AlertManager

    @State private var selectedDay = Calendar.current.startOfDay(for: Date())
    @State private var showSettings = false
    @State private var previousTab = 0
    @State private var tab = 0

    var body: some View {
        Group {
            if !settings.hasAskedHealthKit {
                OnboardingView(alerts: alerts)
            } else {
                mainTabs
            }
        }
        .background(BackgroundView())
        .task {
            if settings.hasAskedHealthKit {
                await health.load()
                health.startObservers { [weak health, weak settings] in
                    guard let health, let settings else { return }
                    Task { @MainActor in
                        alerts.check(nights: health.nights, days: health.days, settings: settings)
                    }
                }
                alerts.check(nights: health.nights, days: health.days, settings: settings)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, settings.hasAskedHealthKit {
                Task {
                    await health.load()
                    alerts.check(nights: health.nights, days: health.days, settings: settings)
                }
            }
        }
    }

    private var mainTabs: some View {
        ZStack(alignment: .bottom) {
            Group {
                if showSettings {
                    ParametresView(alerts: alerts)
                } else {
                    switch tab {
                    case 1: CoeurView(day: $selectedDay)
                    case 2: SommeilView(day: $selectedDay)
                    default: ResumeView(day: $selectedDay)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    // Actualiser + Paramètres dans la même capsule, en haut à droite.
                    HStack(spacing: 0) {
                        Button {
                            Task {
                                await health.load()
                                alerts.check(nights: health.nights, days: health.days, settings: settings)
                            }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.subheadline.weight(.semibold))
                                .rotationEffect(.degrees(health.isLoading ? 360 : 0))
                                .animation(health.isLoading
                                           ? .linear(duration: 0.9).repeatForever(autoreverses: false)
                                           : .default, value: health.isLoading)
                                .frame(width: 44, height: 40)
                        }
                        Rectangle().fill(Color.white.opacity(0.15)).frame(width: 1, height: 22)
                        Button {
                            if showSettings {
                                showSettings = false
                                tab = previousTab
                            } else {
                                previousTab = tab
                                showSettings = true
                            }
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(width: 44, height: 40)
                                .background(showSettings ? Theme.accent.opacity(0.35) : Color.clear,
                                            in: Capsule())
                        }
                    }
                    .foregroundStyle(Theme.text)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.14)))
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                Spacer()
                categoryBar
            }
        }
    }

    /// Barre de catégories préférée de Théo, affinée : flottante, presque
    /// toute la largeur, onglet actif en rose plein.
    private var categoryBar: some View {
        HStack(spacing: 4) {
            categoryButton(index: 0, icon: "heart.fill", label: "Résumé")
            categoryButton(index: 1, icon: "waveform.path.ecg", label: "Cœur")
            categoryButton(index: 2, icon: "moon.fill", label: "Sommeil")
        }
        .padding(6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28).stroke(Color.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.45), radius: 16, y: 6)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    private func categoryButton(index: Int, icon: String, label: String) -> some View {
        let active = !showSettings && tab == index
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                tab = index
                showSettings = false
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                Text(label).font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .foregroundStyle(active ? Color.white : Theme.muted)
            .background {
                if active {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(LinearGradient(colors: [Theme.accent,
                                                      Color(red: 0.92, green: 0.25, blue: 0.48)],
                                             startPoint: .top, endPoint: .bottom))
                        .shadow(color: Theme.accent.opacity(0.45), radius: 8, y: 3)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
