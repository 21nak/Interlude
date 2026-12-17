import Foundation

@main
struct UpdateTests {
    static func sample(tag: String = "v0.1.12", draft: Bool = false, preview: Bool = false, complete: Bool = true) -> ReleaseFeed.Result {
        let assets = complete ? ["SHA256SUMS", "Interlude-0.1.12-Universal.dmg"] : ["SHA256SUMS"]
        let info: [String: Any] = ["tag_name": tag, "draft": draft, "prerelease": preview, "assets": assets]
        return ReleaseFeed.parse(try! JSONSerialization.data(withJSONObject: info))
    }

    @MainActor
    static func main() async {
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
        state.record(.missingCLI, at: 3000)
        precondition(state.outcome == .missingCLI && state.delay(at: 3000) == 86400)
        state.record(.release("0.1.2"), at: 4000)
        precondition(state.outcome == .current && state.releaseURL == nil)
        print("PASS: stable versions, complete assets, trusted URL, daily cadence, retry and cached release")

        let suite = "InterludeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let checker = UpdateChecker(version: "0.1.2", defaults: defaults) { .release("0.1.3") }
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
        let restored = UpdateChecker(version: "0.1.2", defaults: defaults) { .unavailable }
        restored.schedule()
        precondition(!restored.state.automatic && !restored.checking && restored.state.releaseURL != nil)
        let upgraded = UpdateChecker(version: "0.1.3", defaults: defaults) { .release("0.1.3") }
        upgraded.schedule()
        precondition(!upgraded.checking && upgraded.state.releaseURL == nil && !upgraded.state.automatic)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            upgraded.didChange = { if !upgraded.checking { done.resume() } }
            upgraded.check()
        }
        upgraded.didChange = nil
        precondition(upgraded.state.outcome == .current && !upgraded.state.automatic)
        print("PASS: startup check, deduplication, persistent switch, manual check while off, upgrade clears badge")

        if CommandLine.arguments.contains("--live") {
            let result = await Task.detached { ReleaseFeed.fetch() }.value
            guard case .release(let version) = result else { print("Live GitHub check failed: \(result)"); exit(1) }
            print("PASS: GitHub latest stable release v\(version)")
        }
    }
}
