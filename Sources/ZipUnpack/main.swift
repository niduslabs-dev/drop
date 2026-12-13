import Darwin
import Downloads
import Foundation

// zip-unpack <zip> <folder>: run under sandbox-exec, in place of ditto. Exits 0 when
// unpacked, EX_DATAERR when the zip is left to ditto with nothing written, else 1.
let args = CommandLine.arguments
guard args.count == 3 else { exit(EX_USAGE) }
do {
    try ParallelUnzip.run(zip: URL(filePath: args[1]), into: URL(filePath: args[2]))
} catch {
    FileHandle.standardError.write(Data("zip-unpack: \(error)\n".utf8))
    exit(error is ParallelUnzip.Unsupported ? EX_DATAERR : 1)
}
