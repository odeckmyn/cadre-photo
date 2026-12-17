import Foundation

/// How a photo is fitted to the screen.
enum Framing: String, CaseIterable, Identifiable {
    /// Fills the screen when little would be cropped (keeping the faces in frame), shows two
    /// photos side by side when both are the other way round from the screen, else the whole photo.
    case auto
    /// Always the whole photo, over a blurred copy of itself.
    case fit
    /// Always fills the screen, cropping around the faces.
    case fill

    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: String(localized: "Automatique")
        case .fit: String(localized: "Photo entière")
        case .fill: String(localized: "Plein écran")
        }
    }
}

enum TransitionStyle: String, CaseIterable, Identifiable {
    case fade, zoom, slide

    var id: String { rawValue }
    var label: String {
        switch self {
        case .fade: String(localized: "Fondu")
        case .zoom: String(localized: "Fondu zoomé")
        case .slide: String(localized: "Glissement")
        }
    }
}

/// What the frame does during its night hours.
enum NightMode: String, CaseIterable, Identifiable {
    /// Black screen at minimum brightness; the photos come back by themselves in the morning.
    case dim
    /// Lets the iPad lock itself (iOS maintenance and iCloud backup run), but it stays locked
    /// until someone wakes it: an app cannot turn the screen back on.
    case lock

    var id: String { rawValue }
    var label: String {
        switch self {
        case .dim: String(localized: "Écran noir")
        case .lock: String(localized: "Verrouiller l'iPad")
        }
    }
}

/// User preferences, saved in UserDefaults.
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    /// Security-scoped bookmark of the iCloud Drive folder the Mac fills every night.
    @Published var folderBookmark: Data? { didSet { defaults.set(folderBookmark, forKey: "folderBookmark") } }
    @Published var folderName: String { didSet { defaults.set(folderName, forKey: "folderName") } }
    /// Seconds each photo stays on screen.
    @Published var interval: Double { didSet { defaults.set(interval, forKey: "interval") } }
    @Published var showDate: Bool { didSet { defaults.set(showDate, forKey: "showDate") } }
    @Published var showPlace: Bool { didSet { defaults.set(showPlace, forKey: "showPlace") } }
    @Published var kenBurns: Bool { didSet { defaults.set(kenBurns, forKey: "kenBurns") } }
    @Published var framing: Framing { didSet { defaults.set(framing.rawValue, forKey: "framing") } }
    @Published var transition: TransitionStyle { didSet { defaults.set(transition.rawValue, forKey: "transition") } }
    @Published var nightEnabled: Bool { didSet { defaults.set(nightEnabled, forKey: "nightEnabled") } }
    /// Minutes after midnight.
    @Published var nightStart: Int { didSet { defaults.set(nightStart, forKey: "nightStart") } }
    @Published var nightEnd: Int { didSet { defaults.set(nightEnd, forKey: "nightEnd") } }
    @Published var nightMode: NightMode { didSet { defaults.set(nightMode.rawValue, forKey: "nightMode") } }

    init() {
        defaults.register(defaults: [
            "folderName": "",
            "interval": 20.0,
            "showDate": true,
            "showPlace": true,
            "kenBurns": true,
            "nightEnabled": true,
            "nightStart": 23 * 60,
            "nightEnd": 7 * 60,
        ])
        folderBookmark = defaults.data(forKey: "folderBookmark")
        folderName = defaults.string(forKey: "folderName") ?? ""
        #if DEBUG
        // Simulator tests and screenshots: `-demoFolder /path/to/photos` skips the folder picker.
        if let path = defaults.string(forKey: "demoFolder") {
            let url = URL(fileURLWithPath: path, isDirectory: true)
            folderBookmark = try? SharedFolder.bookmark(for: url)
            folderName = url.lastPathComponent
        }
        #endif
        interval = defaults.double(forKey: "interval")
        showDate = defaults.bool(forKey: "showDate")
        showPlace = defaults.bool(forKey: "showPlace")
        kenBurns = defaults.bool(forKey: "kenBurns")
        // "fillScreen" was the setting before `framing` existed.
        framing = defaults.string(forKey: "framing").flatMap(Framing.init(rawValue:))
            ?? (defaults.bool(forKey: "fillScreen") ? .fill : .auto)
        transition = defaults.string(forKey: "transition").flatMap(TransitionStyle.init(rawValue:)) ?? .zoom
        nightEnabled = defaults.bool(forKey: "nightEnabled")
        nightStart = defaults.integer(forKey: "nightStart")
        nightEnd = defaults.integer(forKey: "nightEnd")
        nightMode = defaults.string(forKey: "nightMode").flatMap(NightMode.init(rawValue:)) ?? .dim
    }

    /// Whether `date` falls in the night hours (which may span midnight).
    func isNight(at date: Date) -> Bool {
        guard nightEnabled, nightStart != nightEnd else { return false }
        let time = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minute = (time.hour ?? 0) * 60 + (time.minute ?? 0)
        return nightStart < nightEnd
            ? minute >= nightStart && minute < nightEnd
            : minute >= nightStart || minute < nightEnd
    }

    /// "7:00"-style label of a time stored in minutes after midnight.
    static func timeLabel(_ minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}
