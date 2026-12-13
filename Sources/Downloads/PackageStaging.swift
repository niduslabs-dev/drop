import Extractor
import Foundation

/// Where a zip's installer package is unpacked for Apple's Installer, which keeps reading
/// it while it is open. Apart from the staging areas, so `Extractor.sweepLeftovers` never
/// removes a package from under Installer.
public struct PackageStaging: Sendable {
    public let root: URL

    public init(root: URL = PackageStaging.defaultRoot) { self.root = root }

    /// Per bundle ID, so a debug copy never removes a release copy's packages.
    public static var defaultRoot: URL {
        FileManager.default.temporaryDirectory.appending(
            path: (Bundle.main.bundleIdentifier ?? "dev.niduslabs.drop") + ".packages", directoryHint: .isDirectory)
    }

    /// Unpacks `zip`, which holds only packages, into a folder of its own.
    public func unpack(_ zip: URL, options: UnzipOptions) throws -> (folder: URL, packages: [URL]) {
        let folder = root.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Discards the folder itself on any error.
        let result = try Unzipper.unpack(zip, into: StagingArea(url: folder), options: options)
        guard case .packages(let packages, _) = result else {
            remove(folder)
            throw UnzipError.nothingToInstall
        }
        return (folder, packages)
    }

    public func remove(_ folder: URL) {
        Extractor.removeTree(folder.path)
    }

    /// Removes what an earlier run left, unless Installer is open and may be reading it.
    public func sweep(installerIsRunning: Bool) {
        guard !installerIsRunning else { return }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [] {
            remove(root.appending(path: name))
        }
    }
}
