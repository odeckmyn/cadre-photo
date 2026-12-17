import Foundation

/// Point of a photo to keep in frame (centre of the faces), normalised, origin top left.
struct Focus: Codable, Hashable {
    let x: Double
    let y: Double
}

struct CachedPhoto: Codable, Identifiable, Hashable {
    var id: String { file }
    let file: String
    let date: Date?
    // Absent from sets written before the Mac added them.
    var place: String? = nil
    var focus: Focus? = nil
    var width: Int? = nil
    var height: Int? = nil

    /// Width / height, when the Mac gave the size.
    var aspect: Double? {
        guard let width, let height, height > 0 else { return nil }
        return Double(width) / Double(height)
    }
}

struct LocalManifest: Codable {
    let id: String
    let photos: [CachedPhoto]
    /// false when some files could not be downloaded: the set is fetched again later.
    let complete: Bool
}

/// The photos on screen: the latest set the Mac put in the iCloud Drive folder, or
/// today's pick from a folder of plain photos, copied into the app so the slideshow
/// runs offline.
///
/// The folder is checked every 15 minutes. A new set replaces the current one only
/// once it has been copied; until then, and when offline, the current set stays.
@MainActor
final class DailyCache: ObservableObject {
    @Published private(set) var photos: [CachedPhoto] = []
    @Published private(set) var setID: String?
    @Published private(set) var isRefreshing = false
    @Published private(set) var progressDone = 0
    @Published private(set) var progressTotal = 0
    @Published private(set) var lastError: String?
    @Published private(set) var lastCheck: Date?

    private var complete = false
    private var folder: URL?
    private let root: URL
    private static let checkInterval: TimeInterval = 15 * 60

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        root = support.appendingPathComponent("Sets", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        // Cache of the first version of the app, which read the iCloud Photos library.
        try? FileManager.default.removeItem(at: support.appendingPathComponent("DailyPhotos"))
        loadLatest()
    }

    func url(for photo: CachedPhoto) -> URL? {
        folder?.appendingPathComponent(photo.file)
    }

    var cacheSizeBytes: Int {
        guard let folder,
              let files = try? FileManager.default.contentsOfDirectory(
                  at: folder, includingPropertiesForKeys: [.fileSizeKey])
        else { return 0 }
        return files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    func refreshIfNeeded(settings: AppSettings, force: Bool = false) async {
        guard let bookmark = settings.folderBookmark, !isRefreshing else { return }
        if !force, let lastCheck, Date().timeIntervalSince(lastCheck) < Self.checkInterval { return }

        isRefreshing = true
        lastCheck = Date()
        defer { isRefreshing = false }

        let root = root
        let current = complete ? setID : nil
        let report: @Sendable (Int, Int) -> Void = { [weak self] done, total in
            Task { @MainActor in
                self?.progressDone = done
                self?.progressTotal = total
            }
        }
        let outcome = await Task.detached(priority: .utility) {
            Result {
                try SharedFolder.withFolder(bookmark) { folder in
                    try DailyCache.fetchLatest(from: folder, skipping: current, into: root, progress: report)
                }
            }
        }.value

        switch outcome {
        case .success(let (installed, renewedBookmark)):
            if let renewedBookmark { settings.folderBookmark = renewedBookmark }
            lastError = nil
            if let installed {
                apply(installed.manifest, folder: installed.folder)
                if !installed.manifest.complete {
                    lastError = String(localized: "Lot incomplet (\(installed.manifest.photos.count) photos) : la suite au prochain essai.")
                }
            }
        case .failure(let error):
            lastError = error.localizedDescription
        }
    }

    // MARK: - Copy (off the main thread)

    struct Installed {
        let manifest: LocalManifest
        let folder: URL
    }

    /// Copies the newest set into `root`, or returns nil when it is already there.
    nonisolated static func fetchLatest(
        from folder: URL, skipping current: String?, into root: URL,
        progress: @Sendable (Int, Int) -> Void
    ) throws -> Installed? {
        let fm = FileManager.default
        let id: String
        let wanted: Int
        /// Copies one photo into the set being built, or returns nil when it cannot be read.
        let copy: (Int, URL) -> CachedPhoto?

        if let newest = SharedFolder.setFolders(in: folder).first {
            // A set written by the Mac: copy it as is.
            if newest.lastPathComponent == current { return nil }
            let remote = try SharedFolder.manifest(in: newest)
            id = remote.id
            wanted = remote.photos.count
            copy = { index, partial in
                let entry = remote.photos[index]
                guard let data = try? SharedFolder.readData(newest.appendingPathComponent(entry.file)),
                      (try? data.write(to: partial.appendingPathComponent(entry.file))) != nil
                else { return nil }
                return CachedPhoto(file: entry.file, date: entry.date, place: entry.place,
                                   focus: entry.focus, width: entry.width, height: entry.height)
            }
        } else {
            // Plain photos: a new random pick each day.
            let names = PlainFolder.images(in: folder)
            guard !names.isEmpty else { throw FolderError.noSet }
            id = PlainFolder.setID(for: names)
            if id == current { return nil }
            let picked = Array(names.shuffled().prefix(PlainFolder.perDay))
            wanted = picked.count
            copy = { index, partial in
                let file = String(format: "%03d.jpg", index + 1)
                guard let data = try? SharedFolder.readData(folder.appendingPathComponent(picked[index])),
                      let (jpeg, photo) = PlainFolder.prepare(data, file: file),
                      (try? jpeg.write(to: partial.appendingPathComponent(file))) != nil
                else { return nil }
                return photo
            }
        }

        let partial = root.appendingPathComponent(id + ".partial", isDirectory: true)
        try? fm.removeItem(at: partial)
        try fm.createDirectory(at: partial, withIntermediateDirectories: true)

        var copied: [CachedPhoto] = []
        progress(0, wanted)
        for index in 0..<wanted {
            if let photo = copy(index, partial) { copied.append(photo) }
            progress(index + 1, wanted)
        }
        guard !copied.isEmpty else {
            try? fm.removeItem(at: partial)
            throw FolderError.unreadable(String(localized: "photos pas encore téléchargées"))
        }

        let manifest = LocalManifest(id: id, photos: copied, complete: copied.count == wanted)
        try JSONEncoder().encode(manifest).write(to: partial.appendingPathComponent("manifest.json"))
        let finalFolder = root.appendingPathComponent(id, isDirectory: true)
        try? fm.removeItem(at: finalFolder)
        try fm.moveItem(at: partial, to: finalFolder)

        for entry in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        where entry.lastPathComponent != id {
            try? fm.removeItem(at: entry)
        }
        return Installed(manifest: manifest, folder: finalFolder)
    }

    // MARK: - Local sets

    private func apply(_ manifest: LocalManifest, folder: URL) {
        self.folder = folder
        setID = manifest.id
        complete = manifest.complete
        photos = manifest.photos
    }

    private func loadLatest() {
        let fm = FileManager.default
        let entries = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for entry in entries where entry.lastPathComponent.hasSuffix(".partial") {
            try? fm.removeItem(at: entry)
        }
        for folder in entries.sorted(by: { $0.lastPathComponent > $1.lastPathComponent })
        where !folder.lastPathComponent.hasSuffix(".partial") {
            if let data = try? Data(contentsOf: folder.appendingPathComponent("manifest.json")),
               let manifest = try? JSONDecoder().decode(LocalManifest.self, from: data) {
                apply(manifest, folder: folder)
                return
            }
        }
    }
}
