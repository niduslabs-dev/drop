import Foundation
import ReaderCore

/// What a zip holds, from its table of contents alone.
public enum ZipContents: Sendable, Equatable {
    /// Exactly one app and no package. `path` is its folder inside the zip, such as
    /// `Linea-2.4.1/Linea.app`; `size` is what the whole zip unpacks to.
    case app(path: String, size: UInt64)
    /// Installer packages and no app: the paths inside the zip.
    case packages(paths: [String], size: UInt64)
    case cannotInstall(Reason)
    /// No app or package: Drop shows nothing.
    case nothing

    public enum Reason: Sendable, Equatable {
        case multipleApps(names: [String])
        case appAndPackage
        /// Password-protected.
        case locked
    }

    static let appSuffix = ".app"
    static let packageSuffixes = [".pkg", ".mpkg"]
    /// Where macOS's zip tools keep extended attributes, apart from the files.
    static let metadataFolder = "__MACOSX"

    /// Apps and packages count at the top level, or inside the one folder that wraps
    /// everything. `__MACOSX` and hidden items don't count.
    public static func of(_ archive: ZipArchive) -> ZipContents {
        // Name to whether it is a folder, for the top level and for each folder under it.
        var top: [String: Bool] = [:]
        var second: [String: [String: Bool]] = [:]
        for entry in archive.entries {
            let parts = entry.components
            guard !parts.contains(where: { $0 == metadataFolder || $0.hasPrefix(".") }) else { continue }
            let first = parts[0]
            top[first] = (top[first] ?? false) || parts.count > 1 || entry.kind == .directory
            if parts.count > 1 {
                let folder = parts.count > 2 || entry.kind == .directory
                second[first, default: [:]][parts[1]] = (second[first]?[parts[1]] ?? false) || folder
            }
        }
        var items = top
        var prefix = ""
        var found = installable(items)
        if found.apps.isEmpty, found.packages.isEmpty, top.count == 1, let wrapper = top.first, wrapper.value {
            items = second[wrapper.key] ?? [:]
            prefix = wrapper.key + "/"
            found = installable(items)
        }
        let (apps, packages) = found
        guard !apps.isEmpty || !packages.isEmpty else { return .nothing }
        if archive.entries.contains(where: { $0.isEncrypted && $0.components.first != metadataFolder }) {
            return .cannotInstall(.locked)
        }
        if !apps.isEmpty, !packages.isEmpty { return .cannotInstall(.appAndPackage) }
        if apps.count > 1 { return .cannotInstall(.multipleApps(names: apps)) }
        let size = archive.entries.reduce(UInt64(0)) { total, entry in
            let (sum, overflow) = total.addingReportingOverflow(entry.size)
            return overflow ? .max : sum
        }
        if let app = apps.first { return .app(path: prefix + app, size: size) }
        return .packages(paths: packages.map { prefix + $0 }, size: size)
    }

    private static func installable(_ items: [String: Bool]) -> (apps: [String], packages: [String]) {
        let apps = items.filter { $0.value && $0.key.hasSuffix(appSuffix) }.keys.sorted()
        let packages = items.keys.filter { name in packageSuffixes.contains { name.hasSuffix($0) } }.sorted()
        return (apps, packages)
    }
}
