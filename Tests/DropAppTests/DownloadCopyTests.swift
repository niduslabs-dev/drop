import Downloads
import Foundation
import Installer
import Testing

@testable import DropApp

/// What the panel says when what arrived isn't a disk image.
@MainActor
@Suite struct DownloadCopyTests {
    private static let folder = URL(filePath: "/Users/Shared/Downloads")
    private static let app = folder.appending(path: "Linea-2.4.1/Linea.app")
    private static let zip = Download.zip(folder.appending(path: "Vaultr.zip"))
    private static let safari = Download.app(
        AppDownload(item: .folder(folder.appending(path: "Linea-2.4.1"), app: app), hasPackage: true))

    private func model(_ download: Download, _ state: InstallState) -> PanelModel {
        let model = PanelModel(download: download, origin: .opened, location: .applications, trashImage: true)
        model.state = state
        return model
    }

    @Test func onlyADiskImageOffersToOpenIt() {
        let dmg = Download.diskImage(Self.folder.appending(path: "Linea.dmg"))
        #expect(model(dmg, .reading).openTitle == "Open disk image")
        #expect(model(Self.zip, .reading).openTitle == "Show in Finder")
        #expect(model(Self.safari, .reading).openTitle == "Show in Finder")
        #expect(model(Self.zip, .reading).readingText == "Reading the zip\u{2026}")
        #expect(model(Self.safari, .reading).readingText == "Reading\u{2026}")
        #expect(model(Self.safari, .reading).appName == "Linea")
    }

    @Test func aZipsCardsAreTheBoards() {
        let two = FallbackBoard(
            model: model(Self.zip, .cannotInstall(.multipleApps(names: ["Vaultr Sync.app", "Vaultr.app"])))
        ).copy
        #expect(two.subtitle == "This zip has more than one app.")
        #expect(two.detail == "It has Vaultr and Vaultr Sync. Unzip it in Finder to pick one.")
        #expect(two.primaryTitle == "Show in Finder")
        let both = FallbackBoard(model: model(Self.zip, .cannotInstall(.appAndPackage))).copy
        #expect(both.subtitle == "This zip has an app and an installer package.")
        #expect(both.detail == "Drop can't tell which one you want. Unzip it in Finder to choose.")
        let locked = FallbackBoard(model: model(Self.zip, .cannotInstall(.locked))).copy
        #expect(locked.subtitle == "This zip is locked with a password.")
        #expect(locked.detail == "Drop can't open locked zips. Unzip it in Finder to type the password.")
        let package = FallbackBoard(model: model(Self.zip, .cannotInstall(.packageOnly(names: ["V.pkg"])))).copy
        #expect(package.subtitle == "This zip has an installer package.")
        #expect(package.primary == .openInstaller)
        let nothing = FallbackBoard(model: model(Self.zip, .cannotInstall(.noApp))).copy
        #expect(nothing.subtitle == "No app in this zip.")
        #expect(nothing.primaryTitle == "Show in Finder")
        let folder = FallbackBoard(model: model(Self.safari, .cannotInstall(.appAndPackage))).copy
        #expect(folder.subtitle == "This folder has an app and an installer package.")
        #expect(folder.detail == "Drop can't tell which one you want. Open it in Finder to choose.")
    }

    @Test func theWatcherTakesDiskImagesAndZips() {
        #expect(DownloadsWatcher.isCandidateName("Linea.zip"))
        #expect(DownloadsWatcher.isCandidateName("Linea.DMG"))
        #expect(!DownloadsWatcher.isCandidateName(".Linea.zip"))
        #expect(!DownloadsWatcher.isCandidateName("Linea.zip.download"))
        #expect(DownloadsWatcher.finishedName(forPartial: "Linea.zip.crdownload") == "Linea.zip")
    }
}
