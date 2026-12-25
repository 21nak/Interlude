import AppKit
import IOKit.pwr_mgt

enum MeetingApp: String, CaseIterable, Sendable {
    case dingTalk = "钉钉", feishu = "飞书", tencent = "腾讯"

    init?(client: String) {
        switch client {
        case "com.dingtalk.mac", "com.alibaba.dingtalkmac", "com.dingtalk.meeting", "com.dingtalk.meetingbuddy": self = .dingTalk
        case "com.electron.lark", "com.bytedance.lark": self = .feishu
        case "com.tencent.meeting", "com.tencent.wemeet": self = .tencent
        default: return nil
        }
    }
}

struct MeetingEvidence: Sendable {
    var microphone = false
    var playback = false
    var conferenceAudio = false
    var conferenceProcess = false
    var displayAwake = false
    var conferenceWindow = false
    var floatingWindow = false
    private(set) var windows: [CGRect] = []

    mutating func addWindow(_ frame: CGRect, layer: Int, dedicated: Bool) {
        if layer == Int(CGWindowLevelForKey(.floatingWindow)), frame.width >= 180, frame.height >= 100,
           frame.width <= 680, frame.height <= 480 {
            floatingWindow = true
        } else if layer == 0, frame.width >= 460, frame.height >= 280 {
            if !windows.contains(frame) { windows.append(frame) }
            if dedicated { conferenceWindow = true }
        }
    }

    func confirmationDelay(for app: MeetingApp) -> TimeInterval? {
        if microphone { return 0 }
        let meetingLayout = conferenceWindow || floatingWindow || windows.count > 1 || (app == .tencent && !windows.isEmpty)
        if conferenceAudio { return displayAwake && meetingLayout ? 0 : 3 }
        if conferenceProcess && (displayAwake || conferenceWindow) { return 3 }
        if displayAwake && meetingLayout { return 4.5 }
        if playback && (conferenceProcess || displayAwake || meetingLayout) { return 4.5 }
        return nil
    }
}

struct DesktopCallState {
    private var candidateSince: TimeInterval?
    private var lastSample = -Double.infinity
    private var confirmedAt = -Double.infinity

    mutating func sample(_ evidence: MeetingEvidence, app: MeetingApp, now: TimeInterval) -> Bool {
        if now - lastSample > 4 { candidateSince = nil }
        lastSample = now
        if let delay = evidence.confirmationDelay(for: app) {
            let start = candidateSince ?? now
            candidateSince = start
            if now - start >= delay { confirmedAt = now }
        } else {
            candidateSince = nil
        }
        if now - confirmedAt < 8 && (evidence.playback || evidence.displayAwake) { confirmedAt = now }
        return now - confirmedAt < 8
    }
}

struct DesktopMeetings {
    struct Process: Sendable {
        let app: MeetingApp
        let dedicated: Bool
    }

    @MainActor
    static func runningClients() -> [pid_t: Process] {
        var clients: [pid_t: Process] = [:]
        for application in NSWorkspace.shared.runningApplications {
            guard let bundle = application.bundleIdentifier, let client = MeetingAudio.clientName(bundle),
                  let app = MeetingApp(client: client) else { continue }
            clients[application.processIdentifier] = Process(app: app, dedicated: client == "com.dingtalk.meeting")
        }
        return clients
    }

    static func executablePath(_ pid: pid_t) -> String {
        var path = [UInt8](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return "" }
        return String(decoding: path.prefix { $0 != 0 }, as: UTF8.self)
    }

    private static func meetingHelper(_ executable: String) -> Process? {
        if executable.contains("/Lark Framework.framework/"), executable.hasSuffix("/Libraries/video_conference_sdk") {
            return Process(app: .feishu, dedicated: true)
        }
        if executable.hasSuffix("/DingMeeting.app/Contents/MacOS/DingMeeting") {
            return Process(app: .dingTalk, dedicated: true)
        }
        return nil
    }

    private static func displayAssertions() -> Set<pid_t> {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess,
              let assertions = raw?.takeRetainedValue() as? [Int: [[String: Any]]] else { return [] }
        var result = Set<pid_t>()
        for (pid, entries) in assertions {
            if entries.contains(where: { entry in
                guard let type = entry[kIOPMAssertionTypeKey] as? String, entry[kIOPMAssertionLevelKey] as? Int != 0 else { return false }
                return type == kIOPMAssertionTypePreventUserIdleDisplaySleep || type == kIOPMAssertionTypeNoDisplaySleep
            }) { result.insert(pid_t(pid)) }
        }
        return result
    }

    static func observe(_ running: [pid_t: Process], audio: [MeetingAudio]) -> [MeetingApp: MeetingEvidence] {
        var clients = running
        var result: [MeetingApp: MeetingEvidence] = [:]
        for stream in audio {
            guard let app = MeetingApp(client: stream.client) else { continue }
            if stream.input { result[app, default: MeetingEvidence()].microphone = true }
            if stream.output {
                result[app, default: MeetingEvidence()].playback = true
                if stream.client == "com.dingtalk.meeting" || stream.client == "com.dingtalk.meetingbuddy" || app == .tencent || stream.fromHelper {
                    result[app, default: MeetingEvidence()].conferenceAudio = true
                }
            }
        }
        guard !running.isEmpty else { return result }
        for (parent, process) in running where process.app != .tencent && !process.dedicated {
            var children = [pid_t](repeating: 0, count: 128)
            let count = proc_listchildpids(parent, &children, Int32(children.count * MemoryLayout<pid_t>.stride))
            guard count > 0 else { continue }
            for child in children.prefix(Int(count)) where clients[child] == nil {
                if let helper = meetingHelper(executablePath(child)), helper.app == process.app { clients[child] = helper }
            }
        }
        let awake = displayAssertions()
        for (pid, process) in clients {
            if process.dedicated { result[process.app, default: MeetingEvidence()].conferenceProcess = true }
            if awake.contains(pid) { result[process.app, default: MeetingEvidence()].displayAwake = true }
        }
        guard !result.isEmpty,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return result }
        for window in windows {
            guard let pid = window[kCGWindowOwnerPID as String] as? pid_t, let process = clients[pid],
                  result[process.app] != nil, let layer = window[kCGWindowLayer as String] as? Int,
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { continue }
            result[process.app]?.addWindow(frame, layer: layer, dedicated: process.dedicated)
        }
        return result
    }

    static func audioIdentity(_ executable: String, bundle: String) -> (client: String, dedicated: Bool) {
        switch meetingHelper(executable)?.app {
        case .feishu: return ("com.electron.lark", true)
        case .dingTalk: return ("com.dingtalk.meeting", true)
        default: break
        }
        if executable.hasSuffix("/TencentMeeting.app/Contents/MacOS/TencentMeeting") { return ("com.tencent.meeting", false) }
        if executable.hasSuffix("/DingTalk.app/Contents/MacOS/DingTalk") { return ("com.dingtalk.mac", false) }
        if executable.hasSuffix("/Lark.app/Contents/MacOS/Feishu") { return ("com.electron.lark", false) }
        if executable.lowercased().contains("/ego lite.app/") { return ("com.citrolabs.ego.lite", false) }
        return (bundle, false)
    }
}
