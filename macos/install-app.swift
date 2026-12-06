// Stage on the destination volume so publishing the verified bundle is one rename.
import Darwin
import Foundation

func install(_ source: URL, at destination: URL) throws {
    let fm = FileManager.default
    let parent = destination.deletingLastPathComponent()
    try fm.createDirectory(at: parent, withIntermediateDirectories: true)
    let scratch = parent.appendingPathComponent(".whereami-\(UUID().uuidString)")
    try fm.createDirectory(at: scratch, withIntermediateDirectories: false,
                           attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: scratch) }

    let staged = scratch.appendingPathComponent("WhereAmI.app")
    try fm.copyItem(at: source, to: staged)
    guard let bundle = Bundle(url: staged), bundle.bundleIdentifier == "com.jlsteenwyk.whereami-shell",
          let executable = bundle.executableURL, fm.isExecutableFile(atPath: executable.path) else {
        throw InstallError("The staged WhereAmI bundle is missing its executable or identifier")
    }

    let verify = Process()
    verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    verify.arguments = ["--verify", "--strict", staged.path]
    try verify.run()
    verify.waitUntilExit()
    guard verify.terminationStatus == 0 else { throw InstallError("Staged signature check failed") }

    // EXCL never overwrites a competing first install. SWAP keeps the previous
    // bundle in place on failure, and moves it into scratch only on success.
    if renamex_np(staged.path, destination.path, UInt32(RENAME_EXCL)) == 0 { return }
    guard errno == EEXIST else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    guard Bundle(url: destination)?.bundleIdentifier == bundle.bundleIdentifier else {
        throw InstallError("Another application occupies \(destination.path)")
    }
    if renamex_np(staged.path, destination.path, UInt32(RENAME_SWAP)) != 0 {
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}

struct InstallError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

do {
    try install(URL(fileURLWithPath: CommandLine.arguments[1]),
                at: URL(fileURLWithPath: CommandLine.arguments[2]))
} catch {
    fputs("install-app: \(error)\n", stderr)
    exit(1)
}
