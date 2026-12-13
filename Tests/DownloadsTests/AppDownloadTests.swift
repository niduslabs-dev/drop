import Foundation
import Testing

@testable import Downloads

@Suite struct AppDownloadTests {
    private let before = Date(timeIntervalSinceNow: -60)

    private func app(_ scratch: Scratch, _ path: String, quarantined: Bool = true) throws -> URL {
        let url = try scratch.folder(path)
        try scratch.file(path + "/Contents/Info.plist")
        if quarantined { try setQuarantine(url) }
        return url
    }

    @Test func aNewQuarantinedBareApp() throws {
        let scratch = try Scratch("bare")
        defer { scratch.remove() }
        let url = try app(scratch, "Linea.app")
        let found = try #require(AppDownload.inspect(url, addedSince: before))
        #expect(found.item == .app(url))
        #expect(found.item.itemToTrash() == url)
        #expect(!found.hasPackage)
        // Already there before Drop started looking.
        #expect(AppDownload.inspect(url, addedSince: Date(timeIntervalSinceNow: 60)) == nil)
    }

    @Test func withoutQuarantineOrAsALinkItNeverCounts() throws {
        let scratch = try Scratch("plain")
        defer { scratch.remove() }
        let plain = try app(scratch, "Plain.app", quarantined: false)
        #expect(AppDownload.inspect(plain, addedSince: before) == nil)
        _ = try app(scratch, "folder/Plain.app", quarantined: false)
        #expect(AppDownload.inspect(scratch.root.appending(path: "folder"), addedSince: before) == nil)
        let real = try app(scratch, "elsewhere/Real.app")
        let link = scratch.root.appending(path: "Link.app")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        #expect(AppDownload.inspect(link, addedSince: before) == nil)
    }

    @Test func aFolderHoldingOneApp() throws {
        let scratch = try Scratch("folder")
        defer { scratch.remove() }
        let folder = try scratch.folder("Linea-2.4.1")
        _ = try app(scratch, "Linea-2.4.1/Linea.app")
        try scratch.file("Linea-2.4.1/.DS_Store")
        let found = try #require(AppDownload.inspect(folder, addedSince: before))
        #expect(found.app.lastPathComponent == "Linea.app")
        #expect(found.item.url == folder)
        // Only the app: the whole folder goes.
        #expect(found.item.itemToTrash() == folder)
        // With something else in it, only the app does.
        try scratch.file("Linea-2.4.1/README.txt")
        #expect(found.item.itemToTrash() == found.app)
        #expect(AppDownload.inspect(folder, addedSince: before)?.hasPackage == false)
        try scratch.file("Linea-2.4.1/Extra.pkg")
        #expect(AppDownload.inspect(folder, addedSince: before)?.hasPackage == true)
    }

    @Test func otherFoldersShowNothing() throws {
        let scratch = try Scratch("other")
        defer { scratch.remove() }
        let two = try scratch.folder("two")
        _ = try app(scratch, "two/A.app")
        _ = try app(scratch, "two/B.app")
        let none = try scratch.folder("none")
        try scratch.file("none/readme")
        let deep = try scratch.folder("deep")
        _ = try app(scratch, "deep/inner/A.app")
        let partial = try scratch.folder("A.zip.download")
        _ = try app(scratch, "A.zip.download/A.app")
        let hidden = try scratch.folder(".hidden")
        _ = try app(scratch, ".hidden/A.app")
        for url in [two, none, deep, partial, hidden] {
            #expect(AppDownload.inspect(url, addedSince: before) == nil, "\(url.lastPathComponent)")
        }
    }
}
