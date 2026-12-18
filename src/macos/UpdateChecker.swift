import Foundation

enum ReleaseFeed {
    static let repository = "IdleGoethe/Interlude"
    static let releases = URL(string: "https://github.com/\(repository)/releases")!

    enum Result: Equatable, Sendable {
        case release(String)
        case rateLimited(until: TimeInterval?)
        case unavailable, invalid
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let state: String
            let size: Int
            let sha256: String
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
        guard data.count <= 65536, let info = try? JSONDecoder().decode(Release.self, from: data),
              !info.draft, !info.prerelease, info.tag_name.hasPrefix("v") else { return .invalid }
        let version = String(info.tag_name.dropFirst())
        let uploaded = info.assets.filter {
            $0.state == "uploaded" && $0.size > 0 && $0.sha256.utf8.count == 64 && $0.sha256.allSatisfy(\.isHexDigit)
        }.map(\.name)
        guard components(version) != nil, uploaded.contains("Interlude-\(version)-Universal.dmg"),
              uploaded.contains("SHA256SUMS") else { return .invalid }
        return .release(version)
    }

    static var request: URLRequest {
        let url = releases.appendingPathComponent("latest/download/latest.json")
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue("Interlude-macOS", forHTTPHeaderField: "User-Agent")
        request.httpShouldHandleCookies = false
        return request
    }

    static func trusted(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", url.user == nil, url.password == nil, url.port == nil || url.port == 443 else { return false }
        if url.host == "release-assets.githubusercontent.com" { return true }
        return url == request.url || (url.host == "github.com" && url.path.hasPrefix("/\(repository)/releases/download/") && url.lastPathComponent == "latest.json")
    }

    private final class Redirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(ReleaseFeed.trusted(request.url) ? request : nil)
        }
    }

    static func result(data: Data, response: URLResponse, now: TimeInterval = Date().timeIntervalSince1970) -> Result {
        guard let http = response as? HTTPURLResponse, trusted(http.url) else { return .unavailable }
        if http.statusCode == 429 || http.statusCode == 403 {
            let retry = http.value(forHTTPHeaderField: "Retry-After")
            let exhausted = http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0"
            if http.statusCode == 403 && !exhausted && retry == nil {
                let error = try? JSONDecoder().decode([String: String].self, from: data)
                guard error?["message"]?.localizedCaseInsensitiveContains("rate limit") == true else { return .unavailable }
            }
            var deadlines: [TimeInterval] = []
            if let retry {
                if let seconds = UInt(retry) {
                    deadlines.append(now + TimeInterval(seconds))
                } else {
                    let format = DateFormatter()
                    format.locale = Locale(identifier: "en_US_POSIX")
                    format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
                    if let date = format.date(from: retry) { deadlines.append(date.timeIntervalSince1970) }
                }
            }
            if exhausted || http.statusCode == 429,
               let reset = http.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap(UInt.init) {
                deadlines.append(TimeInterval(reset))
            }
            return .rateLimited(until: deadlines.filter { $0 > now && $0 <= now + 7 * 86400 }.max())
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
        let session = URLSession(configuration: configuration, delegate: Redirects(), delegateQueue: nil)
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
    var retryAt: TimeInterval?
    var consecutiveLimits: Int?

    var releaseURL: URL? {
        guard ReleaseFeed.newer(available, than: installed) else { return nil }
        return ReleaseFeed.releases.appendingPathComponent("tag/v\(available)")
    }

    var downloadURL: URL? {
        releaseURL ?? (outcome.failed ? ReleaseFeed.releases.appendingPathComponent("latest") : nil)
    }

    func delay(at now: TimeInterval) -> TimeInterval {
        guard checkedAt > 0, now >= checkedAt else { return 0 }
        if outcome == .rateLimited, let retryAt { return max(0, retryAt - now) }
        return max(0, checkedAt + (outcome.failed ? 3600 : 86400) - now)
    }

    func blockedUntil(at now: TimeInterval) -> TimeInterval {
        guard checkedAt > 0, now >= checkedAt else { return 0 }
        return outcome == .rateLimited ? retryAt ?? (checkedAt + 3600) : checkedAt + 60
    }

    mutating func record(_ result: ReleaseFeed.Result, at now: TimeInterval) {
        checkedAt = now
        switch result {
        case .rateLimited(let deadline):
            let delays: [TimeInterval] = [300, 600, 1200, 2400, 3600]
            let index = min(max(0, consecutiveLimits ?? 0), delays.count - 1)
            consecutiveLimits = index + 1
            retryAt = max(now + 60, deadline ?? now + delays[index])
            outcome = .rateLimited
            return
        case .release(let version):
            available = ReleaseFeed.newer(version, than: installed) ? version : ""
            outcome = available.isEmpty ? .current : .available
        case .unavailable: outcome = .unavailable
        case .invalid: outcome = .invalid
        }
        consecutiveLimits = nil
        retryAt = nil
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
            if let saved, saved.outcome == .rateLimited, saved.delay(at: Date().timeIntervalSince1970) > 0 {
                state.checkedAt = saved.checkedAt
                state.outcome = .rateLimited
                state.retryAt = saved.retryAt
                state.consecutiveLimits = saved.consecutiveLimits
            }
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
        let now = Date().timeIntervalSince1970
        guard state.blockedUntil(at: now) <= now else { didChange?(); return }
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
