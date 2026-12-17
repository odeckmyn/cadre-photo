import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var cache: DailyCache
    @Environment(\.scenePhase) private var scenePhase

    @State private var now = Date.now
    /// A tap during the night shows the photos until this time.
    @State private var awakeUntil: Date?

    private var asleep: Bool {
        settings.isNight(at: now) && !(awakeUntil.map { now < $0 } ?? false)
    }

    var body: some View {
        ZStack {
            SlideshowView(paused: asleep)
            if asleep {
                NightView(until: AppSettings.timeLabel(settings.nightEnd)) {
                    awakeUntil = .now.addingTimeInterval(15 * 60)
                    now = .now
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 2), value: asleep)
        .task {
            // Looks for a new set in the iCloud Drive folder (DailyCache limits it to every 15 min).
            while !Task.isCancelled {
                await cache.refreshIfNeeded(settings: settings)
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .task {
            while !Task.isCancelled {
                now = .now
                try? await Task.sleep(for: .seconds(20))
            }
        }
        .onChange(of: asleep, initial: true) { _, _ in applyPower() }
        .onChange(of: settings.nightMode) { _, _ in applyPower() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            now = .now
            applyPower()
        }
    }

    /// Keeps the screen on, except at night in lock mode; dims it at night in dim mode.
    private func applyPower() {
        UIApplication.shared.isIdleTimerDisabled = !(asleep && settings.nightMode == .lock)
        if asleep && settings.nightMode == .dim {
            Brightness.dim()
        } else {
            Brightness.restore()
        }
    }
}

/// Black screen shown during the night hours.
private struct NightView: View {
    let until: String
    let wake: () -> Void
    @State private var showHint = true

    var body: some View {
        Color.black
            .overlay {
                if showHint {
                    VStack(spacing: 8) {
                        Image(systemName: "moon.zzz.fill").font(.largeTitle)
                        Text("En veille jusqu'à \(until)")
                        Text("Touchez l'écran pour voir les photos").font(.footnote)
                    }
                    .foregroundStyle(.white.opacity(0.5))
                    .transition(.opacity)
                }
            }
            .ignoresSafeArea()
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
            .contentShape(Rectangle())
            .onTapGesture(perform: wake)
            .task {
                try? await Task.sleep(for: .seconds(10))
                withAnimation(.easeOut(duration: 2)) { showHint = false }
            }
    }
}

/// Screen brightness, lowered for the night and put back in the morning.
@MainActor
enum Brightness {
    /// Saved in UserDefaults so it survives the app being killed overnight.
    private static let key = "brightnessBeforeNight"

    private static var screen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
    }

    static func dim() {
        guard let screen, UserDefaults.standard.object(forKey: key) == nil else { return }
        UserDefaults.standard.set(Double(screen.brightness), forKey: key)
        screen.brightness = 0
    }

    static func restore() {
        guard let saved = UserDefaults.standard.object(forKey: key) as? Double else { return }
        screen?.brightness = CGFloat(saved)
        UserDefaults.standard.removeObject(forKey: key)
    }
}
