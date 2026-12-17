import Foundation

enum ReleaseFeed {
    static let repository = "IdleGoethe/Interlude"
    static let releases = URL(string: "https://github.com/\(repository)/releases")!

    enum Result: Equatable, Sendable {
        case release(String)
        case rateLimited, unavailable, invalid
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let state: String
            let size: Int
        }

        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]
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
        let uploaded = info.assets.filter { $0.state == "uploaded" && $0.size > 0 }.map(\.name)
        guard components(version) != nil, uploaded.contains("Interlude-\(version)-Universal.dmg"),
              uploaded.contains("SHA256SUMS") else { return .invalid }
        return .release(version)
    }

    static var request: URLRequest {
        let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Interlude-macOS", forHTTPHeaderField: "User-Agent")
        request.httpShouldHandleCookies = false
        return request
    }

    static func result(data: Data, response: URLResponse) -> Result {
        guard let http = response as? HTTPURLResponse, http.url == request.url else { return .unavailable }
        if http.statusCode == 429 || (http.statusCode == 403 &&
            (http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" || http.value(forHTTPHeaderField: "Retry-After") != nil)) {
            return .rateLimited
        }
        guard http.statusCode == 200 else { return .unavailable }
        return parse(data)
    }

    static func fetch() async -> Result {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = 20
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            return result(data: data, response: response)
        } catch {
            return .unavailable
        }
    }
}

struct UpdateState: Codable {
    enum Outcome: String, Codable {
        case idle, current, available, rateLimited, unavailable, invalid

        init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer().decode(String.self)
            self = Outcome(rawValue: value) ?? .idle
        }

        var failed: Bool { self == .rateLimited || self == .unavailable || self == .invalid }
    }
    let installed: String
    var automatic = true
    var available = ""
    var checkedAt: TimeInterval = 0
    var outcome = Outcome.idle

    var releaseURL: URL? {
        guard ReleaseFeed.newer(available, than: installed) else { return nil }
        return ReleaseFeed.releases.appendingPathComponent("tag/v\(available)")
    }

    var downloadURL: URL? {
        releaseURL ?? (outcome.failed ? ReleaseFeed.releases.appendingPathComponent("latest") : nil)
    }

    func delay(at now: TimeInterval) -> TimeInterval {
        guard checkedAt > 0, now >= checkedAt else { return 0 }
        return max(0, checkedAt + (outcome.failed ? 3600 : 86400) - now)
    }

    mutating func record(_ result: ReleaseFeed.Result, at now: TimeInterval) {
        checkedAt = now
        switch result {
        case .release(let version):
            available = ReleaseFeed.newer(version, than: installed) ? version : ""
            outcome = available.isEmpty ? .current : .available
        case .rateLimited: outcome = .rateLimited
        case .unavailable: outcome = .unavailable
        case .invalid: outcome = .invalid
        }
    }
}

@MainActor
final class UpdateChecker: NSObject {
    private let defaults: UserDefaults
    private let fetch: @Sendable () async -> ReleaseFeed.Result
    private let key = "InterludeUpdateState"
    private var timer: Timer?
    private(set) var state: UpdateState
    private(set) var checking = false
    var didChange: (() -> Void)?

    init(version: String, defaults: UserDefaults = .standard, fetch: @escaping @Sendable () async -> ReleaseFeed.Result = { await ReleaseFeed.fetch() }) {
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
            let result = await fetch()
            state.record(result, at: Date().timeIntervalSince1970)
            checking = false
            persist()
            schedule()
        }
    }
}
