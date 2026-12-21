import Foundation

enum UpdateInstaller {
    static func prepare(version: String, asset: ReleaseFeed.Release.Asset) async throws -> URL {
        let target = Bundle.main.bundleURL
        let parent = target.deletingLastPathComponent()
        guard ["/Applications", NSHomeDirectory() + "/Applications"].contains(parent.path),
              FileManager.default.isWritableFile(atPath: parent.path),
              ReleaseFeed.newer(version, than: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let file = try await ReleaseFeed.download(asset, version: version)
        defer { try? FileManager.default.removeItem(at: file) }
        return try stage(file, version: version, target: target)
    }

    private static func run(_ executable: String, _ arguments: [String]) throws {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: executable)
        task.arguments = arguments
        task.standardInput = FileHandle.nullDevice
        try task.run()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }
    }

    static func stage(_ file: URL, version: String, target: URL) throws -> URL {
        let manager = FileManager.default
        let work = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target, create: true)
        let mount = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let staged = work.appendingPathComponent("间奏.app")
        do {
            try manager.createDirectory(at: mount, withIntermediateDirectories: false)
            defer { try? run("/bin/rmdir", [mount.path]) }
            try run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-mountpoint", mount.path, file.path])
            defer { try? run("/usr/bin/hdiutil", ["detach", mount.path]) }
            try manager.copyItem(at: mount.appendingPathComponent("间奏.app"), to: staged)
            guard let bundle = Bundle(url: staged), bundle.bundleIdentifier == "io.github.1150405396-cpu.interlude",
                  bundle.infoDictionary?["CFBundleShortVersionString"] as? String == version,
                  bundle.executableURL?.lastPathComponent == "Interlude" else { throw CocoaError(.fileReadCorruptFile) }
            try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", "--all-architectures", staged.path])
            return work
        } catch {
            try? manager.removeItem(at: work)
            throw error
        }
    }

    static func swap(_ work: URL, target: URL) -> Bool {
        renamex_np(work.appendingPathComponent("间奏.app").path, target.path, UInt32(RENAME_SWAP)) == 0
    }
}
