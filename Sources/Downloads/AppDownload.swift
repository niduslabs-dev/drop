import Extractor
import Foundation

/// A download Drop installs from, other than a disk image.
public enum DownloadedItem: Sendable, Equatable {
    case zip(URL)
    /// A bare `.app`, as Safari leaves it after unzipping.
    case app(URL)
    /// A folder holding one `.app`, as Safari leaves a zip with a wrapping folder.
    case folder(URL, app: URL)

    /// What Drop names and reveals: the zip, the `.app` or the folder.
    public var url: URL {
        switch self {
        case .zip(let url), .app(let url), .folder(let url, _): url
        }
    }

    /// What goes to the Trash once the app is installed, looked up at that moment: the zip
    /// or the bare `.app`; a folder goes whole only when it holds nothing but the app
    /// (`.DS_Store` aside), otherwise only the `.app`.
    public func itemToTrash() -> URL {
        guard case .folder(let folder, let app) = self else { return url }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0 != ".DS_Store" } == [app.lastPathComponent] ? folder : app
    }
}

/// Safari's unzipped download, recognised in the watched folder.
public struct AppDownload: Sendable, Equatable {
    public let item: DownloadedItem
    /// An installer package sits beside the app, so Drop can't tell which one installs.
    public let hasPackage: Bool

    public init(item: DownloadedItem, hasPackage: Bool = false) {
        self.item = item
        self.hasPackage = hasPackage
    }

    /// The `.app` itself.
    public var app: URL {
        switch item {
        case .zip(let url), .app(let url): url
        case .folder(_, let app): app
        }
    }

    /// `url`, when it just arrived (added to its folder at or after `date`) and is a
    /// quarantined `.app`, or a folder holding exactly one; nil otherwise. An app the user
    /// moves in without quarantine never counts.
    public static func inspect(_ url: URL, addedSince date: Date) -> AppDownload? {
        let name = url.lastPathComponent
        guard !name.hasPrefix("."), !name.hasSuffix(".download"), isFolder(url),
            let added = try? URL(filePath: url.path).resourceValues(forKeys: [.addedToDirectoryDateKey])
                .addedToDirectoryDate, added >= date
        else { return nil }
        if name.hasSuffix(ZipContents.appSuffix) {
            return isQuarantined(url) ? AppDownload(item: .app(url), hasPackage: false) : nil
        }
        // Libraries, projects and other documents that are folders are not downloads to open.
        guard (try? URL(filePath: url.path).resourceValues(forKeys: [.isPackageKey]))?.isPackage != true,
            let names = try? FileManager.default.contentsOfDirectory(atPath: url.path)
        else { return nil }
        let visible = names.filter { !$0.hasPrefix(".") }
        let apps = visible.filter { $0.hasSuffix(ZipContents.appSuffix) }
            .map { url.appending(path: $0, directoryHint: .isDirectory) }.filter(isFolder)
        guard apps.count == 1, let app = apps.first, isQuarantined(app) else { return nil }
        let hasPackage = visible.contains { name in ZipContents.packageSuffixes.contains { name.hasSuffix($0) } }
        return AppDownload(item: .folder(url, app: app), hasPackage: hasPackage)
    }

    /// A real folder, not a symlink to one.
    private static func isFolder(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
    }

    private static func isQuarantined(_ url: URL) -> Bool {
        (try? Quarantine.read(at: URL(filePath: url.path))) != nil
    }
}
