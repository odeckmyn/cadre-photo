import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var cache: DailyCache
    @Environment(\.dismiss) private var dismiss
    @State private var pickingFolder = false
    @State private var folderError: String?

    private let intervals: [(String, Double)] = [
        (String(localized: "10 secondes"), 10), (String(localized: "20 secondes"), 20),
        (String(localized: "30 secondes"), 30), (String(localized: "1 minute"), 60),
        (String(localized: "2 minutes"), 120), (String(localized: "5 minutes"), 300),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Dossier", value: settings.folderBookmark == nil ? String(localized: "Aucun") : settings.folderName)
                    Button("Choisir le dossier…") { pickingFolder = true }
                    if let folderError {
                        Text(folderError).foregroundStyle(.orange)
                    }
                } header: {
                    Text("Source des photos")
                } footer: {
                    Text("Choisissez un dossier de photos, dans iCloud Drive ou sur l'iPad. Chaque jour, l'app en tire 50 au hasard, les garde sur l'iPad et les affiche sans réseau. S'il contient des lots préparés par un Mac, c'est le plus récent qui s'affiche.")
                }

                Section {
                    Picker("Durée par photo", selection: $settings.interval) {
                        ForEach(intervals, id: \.1) { Text($0.0).tag($0.1) }
                    }
                    Picker("Cadrage", selection: $settings.framing) {
                        ForEach(Framing.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Transition", selection: $settings.transition) {
                        ForEach(TransitionStyle.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Zoom lent", isOn: $settings.kenBurns)
                    Toggle("Afficher le lieu", isOn: $settings.showPlace)
                    Toggle("Afficher la date", isOn: $settings.showDate)
                } header: {
                    Text("Affichage")
                } footer: {
                    Text("Automatique : la photo remplit l'écran quand elle s'y prête, cadrée sur les visages. Deux photos en hauteur s'affichent côte à côte.")
                }

                Section {
                    Toggle("Veille la nuit", isOn: $settings.nightEnabled)
                    if settings.nightEnabled {
                        DatePicker("De", selection: time(\.nightStart), displayedComponents: .hourAndMinute)
                        DatePicker("À", selection: time(\.nightEnd), displayedComponents: .hourAndMinute)
                        Picker("Pendant la veille", selection: $settings.nightMode) {
                            ForEach(NightMode.allCases) { Text($0.label).tag($0) }
                        }
                    }
                } header: {
                    Text("Nuit")
                } footer: {
                    Text(nightFooter)
                }

                Section {
                    if cache.isRefreshing {
                        LabeledContent("Récupération", value: "\(cache.progressDone)/\(cache.progressTotal)")
                    } else {
                        LabeledContent("Photos en cache", value: "\(cache.photos.count)")
                        LabeledContent("Lot du", value: setLabel)
                        LabeledContent("Espace utilisé",
                                       value: ByteCountFormatter.string(fromByteCount: Int64(cache.cacheSizeBytes),
                                                                        countStyle: .file))
                        if let lastCheck = cache.lastCheck {
                            LabeledContent("Dernière vérification",
                                           value: lastCheck.formatted(date: .omitted, time: .shortened))
                        }
                    }
                    if let error = cache.lastError {
                        Text(error).foregroundStyle(.orange)
                    }
                    Button("Vérifier maintenant") {
                        Task { await cache.refreshIfNeeded(settings: settings, force: true) }
                    }
                    .disabled(cache.isRefreshing || settings.folderBookmark == nil)
                } header: {
                    Text("Photos du jour")
                } footer: {
                    Text("Astuce : pour un cadre dédié, activez l'Accès guidé (Réglages › Accessibilité) et laissez l'iPad branché.")
                }
            }
            .navigationTitle("Réglages")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
            .fileImporter(isPresented: $pickingFolder, allowedContentTypes: [.folder]) { result in
                switch result {
                case .success(let url):
                    do {
                        settings.folderName = url.lastPathComponent
                        settings.folderBookmark = try SharedFolder.bookmark(for: url)
                        folderError = nil
                    } catch {
                        folderError = String(localized: "Impossible de garder l'accès à ce dossier : \(error.localizedDescription)")
                    }
                case .failure(let error):
                    folderError = error.localizedDescription
                }
            }
        }
    }

    private var nightFooter: String {
        switch settings.nightMode {
        case .dim:
            String(localized: "Écran noir : luminosité au minimum, les photos reviennent toutes seules le matin. Touchez l'écran pour les voir pendant la nuit.")
        case .lock:
            String(localized: "Verrouiller : l'iPad se verrouille selon son réglage Verrouillage automatique (Réglages › Luminosité et affichage, pas sur « Jamais »), ce qui laisse iOS faire sa maintenance et ses sauvegardes. Le matin, il faut le réveiller à la main : une app ne peut pas rallumer l'écran.")
        }
    }

    /// A time of day stored in minutes after midnight, as a Date for DatePicker.
    private func time(_ keyPath: ReferenceWritableKeyPath<AppSettings, Int>) -> Binding<Date> {
        Binding(
            get: {
                let minutes = settings[keyPath: keyPath]
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let time = Calendar.current.dateComponents([.hour, .minute], from: date)
                settings[keyPath: keyPath] = (time.hour ?? 0) * 60 + (time.minute ?? 0)
            }
        )
    }

    /// "2026-12-15T233012" -> "15 déc. 2026 à 23:30" (a plain folder's id adds "-<hash>")
    private var setLabel: String {
        guard let id = cache.setID else { return "—" }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd'T'HHmmss"
        guard let date = parser.date(from: String(id.prefix(17))) else { return id }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
