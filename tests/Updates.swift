import Foundation

@main
struct UpdateTests {
    static func sample(tag: String = "v0.1.12", draft: Bool = false, preview: Bool = false,
                       complete: Bool = true, state: String = "uploaded", size: Int = 96,
                       status: Int = 200, headers: [String: String] = [:]) -> ReleaseFeed.Result {
        let hash = String(repeating: "a", count: 64)
        var assets: [[String: Any]] = [["name": "SHA256SUMS", "state": "uploaded", "size": size, "sha256": hash]]
        if complete { assets.append(["name": "Interlude-0.1.12-Universal.dmg", "state": state, "size": 1626988, "sha256": hash]) }
        let info: [String: Any] = ["tag_name": tag, "draft": draft, "prerelease": preview, "assets": assets]
        let response = HTTPURLResponse(url: ReleaseFeed.request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!
        return ReleaseFeed.result(data: try! JSONSerialization.data(withJSONObject: info), response: response, now: 1000)
    }

    @MainActor
    static func main() async {
        let request = ReleaseFeed.request
        precondition(request.url?.absoluteString == "https://github.com/IdleGoethe/Interlude/releases/latest/download/latest.json")
        precondition(ReleaseFeed.trusted(URL(string: "https://github.com/IdleGoethe/Interlude/releases/download/v0.2.2/latest.json")))
        precondition(ReleaseFeed.trusted(URL(string: "https://release-assets.githubusercontent.com/file")))
        precondition(!ReleaseFeed.trusted(URL(string: "http://release-assets.githubusercontent.com/file")))
        precondition(!ReleaseFeed.trusted(URL(string: "https://github.com/other/Interlude/releases/download/v0.2.2/latest.json")))
        precondition(request.httpMethod == "GET" && request.httpBody == nil && !request.httpShouldHandleCookies)
        precondition(request.value(forHTTPHeaderField: "Authorization") == nil && request.value(forHTTPHeaderField: "Cookie") == nil)
        precondition(request.value(forHTTPHeaderField: "User-Agent") == "Interlude-macOS" && request.timeoutInterval == 20)
        precondition(sample(status: 401) == .unavailable && sample(status: 403) == .unavailable && sample(status: 503) == .unavailable)
        precondition(sample(status: 403, headers: ["X-RateLimit-Remaining": "0"]) == .rateLimited(until: nil))
        precondition(sample(status: 403, headers: ["Retry-After": "60"]) == .rateLimited(until: 1060) && sample(status: 429) == .rateLimited(until: nil))
        precondition(sample(status: 429, headers: ["Retry-After": "Thu, 01 Jan 1970 00:30:00 GMT"]) == .rateLimited(until: 1800))
        precondition(sample(status: 403, headers: ["Retry-After": "60", "X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "1600"]) == .rateLimited(until: 1600))
        precondition(sample(status: 429, headers: ["Retry-After": "garbage", "X-RateLimit-Reset": "900"]) == .rateLimited(until: nil))
        precondition(sample(state: "starter") == .invalid && sample(size: 0) == .invalid)
        print("PASS: anonymous GitHub request, HTTP errors, rate limits and incomplete uploads")
        precondition(ReleaseFeed.newer("0.1.10", than: "0.1.9"))
        precondition(ReleaseFeed.newer("1.0.0", than: "0.99.99"))
        precondition(!ReleaseFeed.newer("0.1.2", than: "0.1.2"))
        precondition(!ReleaseFeed.newer("0.1.2", than: "0.10.0"))
        for invalid in ["1.2", "1..2", "0.1.3-beta", "0.-1.3", "01.1.2", "0.1.2/path", "0.0.0.1"] {
            precondition(ReleaseFeed.components(invalid) == nil)
        }
        precondition(sample() == .release("0.1.12"))
        precondition(sample(tag: "v0.1.13") == .invalid)
        precondition(sample(draft: true) == .invalid && sample(preview: true) == .invalid)
        precondition(sample(complete: false) == .invalid && ReleaseFeed.parse(Data()) == .invalid)
        var state = UpdateState(installed: "0.1.2")
        state.record(sample(), at: 1000)
        precondition(state.outcome == .available && state.releaseURL?.absoluteString == "https://github.com/IdleGoethe/Interlude/releases/tag/v0.1.12")
        precondition(state.delay(at: 999) == 0 && state.delay(at: 1000) == 86400 && state.delay(at: 87400) == 0)
        state.record(.unavailable, at: 2000)
        precondition(state.delay(at: 2000) == 3600 && state.available == "0.1.12" && state.outcome == .unavailable)
        state.record(.rateLimited(until: 3301), at: 3000)
        precondition(state.outcome == .rateLimited && state.delay(at: 3000) == 301 && state.downloadURL == state.releaseURL)
        precondition(state.blockedUntil(at: 3300) == 3301 && state.delay(at: 3301) == 0)
        state.record(.release("0.1.2"), at: 4000)
        precondition(state.blockedUntil(at: 4000) == 4060 && state.retryAt == nil && state.consecutiveLimits == nil)
        precondition(state.outcome == .current && state.releaseURL == nil && state.downloadURL == nil)
        state.record(.unavailable, at: 5000)
        precondition(state.releaseURL == nil && state.downloadURL?.absoluteString == "https://github.com/IdleGoethe/Interlude/releases/latest")
        print("PASS: stable versions, complete assets, trusted URL, daily cadence, retry and cached release")
        for delay in [300, 600, 1200, 2400, 3600, 3600] {
            state.record(.rateLimited(until: nil), at: 5000)
            precondition(state.delay(at: 5000) == Double(delay))
        }

        let suite = "InterludeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let legacy = #"{"installed":"0.1.2","automatic":false,"available":"","checkedAt":123,"outcome":"missingCLI"}"#
        defaults.set(Data(legacy.utf8), forKey: "InterludeUpdateState")
        let migrated = UpdateChecker(version: "0.1.3", defaults: defaults) { (.unavailable, nil) }
        migrated.schedule()
        precondition(!migrated.state.automatic && !migrated.checking && migrated.state.outcome == .idle)
        defaults.removeObject(forKey: "InterludeUpdateState")
        print("PASS: preserve opt-out when upgrading from 0.1.2 without GitHub CLI")
        let checker = UpdateChecker(version: "0.1.2", defaults: defaults) { (.release("0.1.3"), nil) }
        var starts = 0
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            checker.didChange = {
                if checker.checking { starts += 1 } else { done.resume() }
            }
            checker.schedule()
            checker.check()
            checker.schedule()
        }
        checker.didChange = nil
        precondition(starts == 1 && checker.state.available == "0.1.3")
        checker.schedule()
        precondition(!checker.checking)
        checker.setAutomatic(false)
        let restored = UpdateChecker(version: "0.1.2", defaults: defaults) { (.unavailable, nil) }
        restored.schedule()
        precondition(!restored.state.automatic && !restored.checking && restored.state.releaseURL != nil)
        let upgraded = UpdateChecker(version: "0.1.3", defaults: defaults) { (.release("0.1.3"), nil) }
        upgraded.schedule()
        precondition(!upgraded.checking && upgraded.state.releaseURL == nil && !upgraded.state.automatic)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            upgraded.didChange = { if !upgraded.checking { done.resume() } }
            upgraded.check()
        }
        upgraded.didChange = nil
        precondition(upgraded.state.outcome == .current && !upgraded.state.automatic)
        print("PASS: startup check, deduplication, persistent switch, manual check while off, upgrade clears badge")
        upgraded.check()
        precondition(!upgraded.checking)
        let now = Date().timeIntervalSince1970
        state.record(.rateLimited(until: now + 7200), at: now)
        defaults.set(try! JSONEncoder().encode(state), forKey: "InterludeUpdateState")
        for version in [state.installed, "0.2.2"] {
            let limited = UpdateChecker(version: version, defaults: defaults) { fatalError("Unexpected request") }
            limited.check()
            limited.setAutomatic(false)
            limited.setAutomatic(true)
            precondition(!limited.checking && limited.state.blockedUntil(at: now) == now + 7200)
            limited.setAutomatic(false)
        }
        print("PASS: rate limit deadlines, backoff, restart, upgrade and manual cooldown")

        if let index = CommandLine.arguments.firstIndex(of: "--manifest") {
            let data = try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
            precondition(ReleaseFeed.parse(data) == .release(CommandLine.arguments[index + 2]))
            let release = try! JSONDecoder().decode(ReleaseFeed.Release.self, from: data)
            let folder = URL(fileURLWithPath: CommandLine.arguments[index + 1]).deletingLastPathComponent()
            for asset in release.assets {
                precondition(asset.authenticated)
                try! asset.verify(folder.appendingPathComponent(asset.name))
                let altered = ReleaseFeed.Release.Asset(name: asset.name + "x", state: asset.state, size: asset.size, sha256: asset.sha256, signature: asset.signature)
                precondition(!altered.authenticated)
                precondition((try? asset.verify(folder.appendingPathComponent("latest.json"))) == nil)
            }
            let test = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try! FileManager.default.createDirectory(at: test, withIntermediateDirectories: false)
            defer { try? FileManager.default.removeItem(at: test) }
            let target = test.appendingPathComponent("间奏.app")
            try! FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
            let package = release.assets.first { $0.name.hasSuffix(".dmg") }!
            defaults.removeObject(forKey: "InterludeUpdateState")
            let candidate = CommandLine.arguments[index + 2]
            let update = UpdateChecker(version: "0.0.0", defaults: defaults) { (.release(candidate), package) }
            update.prepare = { version, asset in
                try UpdateInstaller.stage(folder.appendingPathComponent(asset.name), version: version, target: target)
            }
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                update.didChange = { if !update.checking { done.resume() } }
                update.schedule()
            }
            update.didChange = nil
            precondition(update.phase == "ready")
            let staged = update.pending!
            precondition(UpdateInstaller.swap(staged, target: target))
            precondition(FileManager.default.fileExists(atPath: target.appendingPathComponent("Contents/MacOS/Interlude").path))
            precondition(UpdateInstaller.swap(staged, target: target))
            precondition(try! FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
            update.setAutomatic(false)
            precondition(update.pending == nil && !FileManager.default.fileExists(atPath: staged.path))
            print("PASS: signed assets, tamper rejection, isolated install and rollback")
            print("PASS: generated latest.json")
        }
        if CommandLine.arguments.contains("--live") {
            let result = await ReleaseFeed.fetch()
            guard case .release(let version) = result else { print("Live GitHub check failed: \(result)"); exit(1) }
            print("PASS: anonymous GitHub latest stable release v\(version)")
        }
    }
}
