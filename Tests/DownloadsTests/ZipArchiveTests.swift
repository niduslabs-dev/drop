import Foundation
import ReaderCore
import Testing

@testable import Downloads

@Suite struct ZipArchiveTests {
    /// Input piped into `zip` gets a zip64 record although every field would fit without
    /// one, as does a zip with an item over 4 GB.
    @Test func readsTheZip64RecordZipAddsToSmallFields() throws {
        let scratch = try Scratch("zip64")
        defer { scratch.remove() }
        let url = scratch.root.appending(path: "piped.zip")
        try #require(try run("/bin/sh", ["-c", "printf hello | /usr/bin/zip -q '\(url.path)' -"]) == 0)
        let bytes = [UInt8](try Data(contentsOf: url))
        #expect(bytes.count > 22 && bytes[bytes.count - 42..<bytes.count - 38].elementsEqual([0x50, 0x4B, 0x06, 0x07]))
        let archive = try ZipArchive(url: url)
        #expect(archive.entries.map(\.path) == ["-"])
        try archive.checkLayout()
        #expect(try archive.contents(of: archive.entries[0]) == Array("hello".utf8))
    }

    @Test func refusesAZip64RecordThatDisagrees() throws {
        let scratch = try Scratch("zip64-two")
        defer { scratch.remove() }
        let url = scratch.root.appending(path: "piped.zip")
        try #require(try run("/bin/sh", ["-c", "printf hello | /usr/bin/zip -q '\(url.path)' -"]) == 0)
        var bytes = [UInt8](try Data(contentsOf: url))
        // The entry count in the plain end record.
        bytes[bytes.count - 12] = 2
        try Data(bytes).write(to: url)
        #expect(throws: ReaderError.self) { try ZipArchive(url: url) }
    }
}
