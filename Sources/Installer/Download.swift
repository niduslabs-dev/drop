import Downloads
import Foundation

/// What one session installs from.
public enum Download: Sendable, Equatable {
    case diskImage(URL)
    case zip(URL)
    /// Safari's unzipped `.app`, or the folder holding it.
    case app(AppDownload)

    /// What arrived: what Drop names, reveals and remembers.
    public var url: URL {
        switch self {
        case .diskImage(let url), .zip(let url): url
        case .app(let found): found.item.url
        }
    }

    /// The file whose name stands for the app's before the app is read, and whose
    /// quarantine the installed copy gets.
    public var appSource: URL {
        switch self {
        case .diskImage(let url), .zip(let url): url
        case .app(let found): found.app
        }
    }

    /// What goes to the Trash once installed (`DownloadedItem.itemToTrash()`).
    public func itemToTrash() -> URL {
        switch self {
        case .diskImage(let url), .zip(let url): url
        case .app(let found): found.item.itemToTrash()
        }
    }
}
