import Foundation
import ReaderCore
import Synchronization

/// One folder of a zip seen as a `FileSystem`, so the app's `Info.plist`, icon and signer
/// are read before anything is unpacked. Rooted at the folder that holds the app.
///
/// Reads are cheapest forwards: going back in a compressed file starts it again.
public final class ZipFileSystem: FileSystem {
    public let kind = "Zip"
    public let volumeName: String
    /// No device: files are read through `readData`.
    public let device: any BlockDevice = NoDevice()

    private struct Node {
        var entry: Entry
        var zip: ZipEntry?
        var children: [String: Int] = [:]
    }

    private struct Cursor: @unchecked Sendable {
        var index: Int
        var stream: ZipStream
    }

    private let archive: ZipArchive
    private let nodes: [Node]
    private let cursor = Mutex<Cursor?>(nil)

    /// `folder` is a path inside the zip, "" for its top level.
    public init(_ archive: ZipArchive, folder: String = "") throws {
        self.archive = archive
        volumeName = archive.url.lastPathComponent
        func node(_ id: Int, _ name: String, _ kind: Entry.Kind, _ zip: ZipEntry?) -> Node {
            Node(
                entry: Entry(
                    id: UInt64(id), name: name, kind: kind, mode: zip?.mode ?? 0o755, size: zip?.size ?? 0,
                    isCompressed: false, isHardLink: false), zip: zip)
        }
        var nodes = [node(0, volumeName, .directory, nil)]
        let prefix = folder.isEmpty ? [] : folder.split(separator: "/").map(String.init)
        for entry in archive.entries {
            let parts = entry.components
            guard parts.count > prefix.count, Array(parts.prefix(prefix.count)) == prefix else { continue }
            var parent = 0
            for (depth, name) in parts.dropFirst(prefix.count).enumerated() {
                let isLast = depth == parts.count - prefix.count - 1
                if let existing = nodes[parent].children[name] {
                    if isLast { nodes[existing] = updated(nodes[existing], with: entry) }
                    parent = existing
                } else {
                    let id = nodes.count
                    nodes.append(node(id, name, isLast ? entry.kind : .directory, isLast ? entry : nil))
                    nodes[parent].children[name] = id
                    parent = id
                }
            }
        }
        self.nodes = nodes

        func updated(_ old: Node, with zip: ZipEntry) -> Node {
            var new = node(Int(old.entry.id), old.entry.name, zip.kind, zip)
            new.children = old.children
            return new
        }
    }

    public var root: Entry { nodes[0].entry }

    public func children(of directory: Entry) throws -> [Entry] {
        guard directory.kind == .directory else { throw ReaderError.notADirectory }
        return nodes[Int(directory.id)].children.values.sorted().map { nodes[$0].entry }
    }

    public func extents(of file: Entry) throws -> [Extent] {
        guard file.kind == .file else { throw ReaderError.corrupt("\(file.name) is not a file") }
        return file.size == 0 ? [] : [Extent(fileOffset: 0, deviceOffset: 0, length: file.size)]
    }

    public func readData(
        of file: Entry, in extent: Extent, at fileOffset: UInt64, into buffer: UnsafeMutableRawBufferPointer
    ) throws {
        let index = Int(file.id)
        guard let zip = nodes[index].zip else { throw ReaderError.corrupt("\(file.name) has no data") }
        try cursor.withLock { cursor in
            if cursor?.index != index || cursor!.stream.position > fileOffset {
                cursor = Cursor(index: index, stream: try ZipStream(archive, zip))
            }
            try cursor!.stream.skip(to: fileOffset)
            try cursor!.stream.read(buffer)
        }
    }

    public func symlinkTarget(of link: Entry) throws -> String {
        guard link.kind == .symlink, let zip = nodes[Int(link.id)].zip else { throw ReaderError.notASymlink }
        return String(decoding: try archive.contents(of: zip, limit: ZipArchive.maxSymlinkTarget), as: UTF8.self)
    }

    public func xattrs(of entry: Entry) throws -> [String: XattrValue] { [:] }

    private struct NoDevice: BlockDevice {
        var size: UInt64 { 0 }
        func read(at offset: UInt64, into buffer: UnsafeMutableRawBufferPointer) throws {
            throw ReaderError.outOfBounds
        }
    }
}
