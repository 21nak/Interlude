import Foundation

enum ReleaseFeed {
    static let repository = "IdleGoethe/Interlude"
    static let releases = URL(string: "https://github.com/\(repository)/releases")!

    enum Result: Equatable, Sendable {
        case release(String)
        case missingCLI, unavailable, invalid
    }

    private struct Release: Decodable {
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let assets: [String]
    }

    static func components(_ version: String) -> [Int]? {
        let fields = version.split(separator: ".", omittingEmptySubsequences: false)
        guard fields.count == 3 else { return nil }
        var numbers: [Int] = []
        for field in fields {
            guard let number = Int(field), number >= 0, String(number) == field else { return nil }
            numbers.append(number)
        }
        return numbers
    }

    static func newer(_ candidate: String, than installed: String) -> Bool {
        guard let target = components(candidate), let current = components(installed) else { return false }
        return current.lexicographicallyPrecedes(target)
    }

    static func parse(_ data: Data) -> Result {
        guard let info = try? JSONDecoder().decode(Release.self, from: data),
              !info.draft, !info.prerelease, info.tag_name.hasPrefix("v") else { return .invalid }
        let version = String(info.tag_name.dropFirst())
        guard components(version) != nil, info.assets.contains("Interlude-\(version)-Universal.dmg"),
              info.assets.contains("SHA256SUMS") else { return .invalid }
        return .release(version)
    }

    static func fetch() -> Result {
        let locations = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"]
        guard let executable = locations.first(where: FileManager.default.isExecutableFile(atPath:)) else { return .missingCLI }
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["api", "--hostname", "github.com", "repos/\(repository)/releases/latest",
                             "--jq", "{tag_name,draft,prerelease,assets:[.assets[]|select(.state==\"uploaded\")|.name]}"]
        var environment = ProcessInfo.processInfo.environment
        environment["GH_PROMPT_DISABLED"] = "1"
        environment["GH_NO_UPDATE_NOTIFIER"] = "1"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardOutput = output
        do { try process.run() } catch { return .unavailable }
        let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 20, execute: timeout)
        defer { timeout.cancel() }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return .unavailable }
        return parse(data)
    }
}

struct UpdateState: Codable {
    enum Outcome: String, Codable { case idle, current, available, missingCLI, unavailable, invalid }
    let installed: String
    var automatic = true
    var available = ""
    var checkedAt: TimeInterval = 0
    var outcome = Outcome.idle

    var releaseURL: URL? {
        guard ReleaseFeed.newer(available, than: installed) else { return nil }
        return ReleaseFeed.releases.appendingPathComponent("tag/v\(available)")
    }

    func delay(at now: TimeInterval) -> TimeInterval {
        guard checkedAt > 0, now >= checkedAt else { return 0 }
        let retry = outcome == .unavailable || outcome == .invalid
        return max(0, checkedAt + (retry ? 3600 : 86400) - now)
    }

    mutating func record(_ result: ReleaseFeed.Result, at now: TimeInterval) {
        checkedAt = now
        switch result {
        case .release(let version):
            available = ReleaseFeed.newer(version, than: installed) ? version : ""
            outcome = available.isEmpty ? .current : .available
        case .missingCLI: outcome = .missingCLI
        case .unavailable: outcome = .unavailable
        case .invalid: outcome = .invalid
        }
    }
}

@MainActor
final class UpdateChecker: NSObject {
    private let defaults: UserDefaults
    private let fetch: @Sendable () -> ReleaseFeed.Result
    private let key = "InterludeUpdateState"
    private var timer: Timer?
    private(set) var state: UpdateState
    private(set) var checking = false
    var didChange: (() -> Void)?

    init(version: String, defaults: UserDefaults = .standard, fetch: @escaping @Sendable () -> ReleaseFeed.Result = { ReleaseFeed.fetch() }) {
        self.defaults = defaults
        self.fetch = fetch
        let saved = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(UpdateState.self, from: $0) }
        if let saved, saved.installed == version {
            state = saved
        } else {
            state = UpdateState(installed: version, automatic: saved?.automatic ?? true)
        }
        super.init()
    }

    func setAutomatic(_ enabled: Bool) {
        state.automatic = enabled
        persist()
        schedule()
    }

    private func persist() {
        defaults.set(try? JSONEncoder().encode(state), forKey: key)
        didChange?()
    }

    @objc func schedule() {
        timer?.invalidate()
        timer = nil
        guard state.automatic, !checking else { return }
        let delay = state.delay(at: Date().timeIntervalSince1970)
        if delay == 0 { check(); return }
        let next = Timer(fireAt: Date(timeIntervalSinceNow: delay), interval: 0, target: self, selector: #selector(schedule), userInfo: nil, repeats: false)
        next.tolerance = min(60, delay / 10)
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    func check() {
        guard !checking else { return }
        checking = true
        didChange?()
        Task {
            let result = await Task.detached(priority: .utility, operation: fetch).value
            state.record(result, at: Date().timeIntervalSince1970)
            checking = false
            persist()
            schedule()
        }
    }
}
