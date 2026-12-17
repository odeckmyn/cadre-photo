import Foundation

/// A set of photos written by the Mac: <folder>/<set id>/manifest.json + 001.jpg…
/// Without any set, the folder is read as plain photos (see PlainFolder).
struct RemoteManifest: Decodable {
    struct Entry: Decodable {
        let file: String
        let date: Date?
        let place: String?
        let focus: Focus?
        let width: Int?
        let height: Int?
    }

    let id: String
    let photos: [Entry]
}

enum FolderError: LocalizedError {
    case noAccess
    case noSet
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .noAccess:
            String(localized: "Impossible d'ouvrir le dossier iCloud Drive. Choisissez-le à nouveau dans les réglages.")
        case .noSet:
            String(localized: "Aucune photo dans ce dossier pour l'instant. Ajoutez-y des photos (JPEG, HEIC ou PNG), ou choisissez-en un autre dans les réglages.")
        case .unreadable(let detail):
            String(localized: "Le dernier lot n'est pas encore lisible (\(detail)). Nouvel essai dans 15 minutes.")
        }
    }
}

/// Access to the iCloud Drive folder chosen by the user (security-scoped bookmark).
/// Every call blocks while iCloud downloads files: call off the main thread.
enum SharedFolder {
    static func bookmark(for url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try url.bookmarkData()
    }

    /// Resolves the bookmark and runs `body` with access to the folder.
    /// Also returns a fresh bookmark when the stored one went stale.
    static func withFolder<T>(_ bookmark: Data, _ body: (URL) throws -> T) throws -> (T, Data?) {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
        else { throw FolderError.noAccess }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let renewed = stale ? try? url.bookmarkData() : nil
        return (try body(url), renewed)
    }

    /// Set folders, newest first. Set ids are timestamps, so names sort by date.
    /// Set folders are named like "2026-12-15T233012": a photo file such as
    /// "2024 vacances.jpg" also starts with a digit, but has an extension.
    static func setFolders(in root: URL) -> [URL] {
        names(in: root)
            .filter { $0.first?.isNumber == true && !$0.contains(".") }
            .sorted(by: >)
            .map { root.appendingPathComponent($0, isDirectory: true) }
    }

    /// Names of the items directly inside `folder`, downloaded or not.
    static func names(in folder: URL) -> [String] {
        var names: [String] = []
        coordinatedRead(folder) { url in
            names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        }
        // Files not downloaded yet show up as ".name.icloud".
        return names.map { name in
            name.hasPrefix(".") && name.hasSuffix(".icloud") ? String(name.dropFirst().dropLast(7)) : name
        }
        .filter { !$0.hasPrefix(".") }
    }

    static func manifest(in set: URL) throws -> RemoteManifest {
        let data = try readData(set.appendingPathComponent("manifest.json"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(RemoteManifest.self, from: data)
        } catch {
            throw FolderError.unreadable(String(localized: "manifest invalide"))
        }
    }

    static func readData(_ file: URL) throws -> Data {
        try? FileManager.default.startDownloadingUbiquitousItem(at: file)
        var result: Result<Data, Error> = .failure(FolderError.unreadable(file.lastPathComponent))
        coordinatedRead(file) { url in
            result = Result { try Data(contentsOf: url) }
        }
        return try result.mapError { _ in FolderError.unreadable(file.lastPathComponent) }.get()
    }

    /// Reading through a file coordinator makes iCloud download the file first.
    private static func coordinatedRead(_ url: URL, _ body: (URL) -> Void) {
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error, byAccessor: body)
    }
}
