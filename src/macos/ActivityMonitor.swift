import CoreAudio
import CoreGraphics
import Foundation

enum PauseReason: String {
    case none = "", meeting, idle, sleep

    static func current(meeting: Bool, idleMinutes: Int, inactiveSeconds: Double, training: Bool) -> Self {
        if meeting { return .meeting }
        if !training && idleMinutes > 0 && inactiveSeconds >= Double(idleMinutes * 60) { return .idle }
        return .none
    }

    static var inactiveSeconds: Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: UInt32.max)!)
    }
}

struct MeetingAudio: Sendable {
    private static let conferences = [
        "com.dingtalk.meeting", "com.dingtalk.meetingbuddy", "com.tencent.meeting", "com.tencent.wemeet",
        "us.zoom.xos", "us.zoom.caphost", "com.cisco.webexmeetingsapp", "com.apple.facetime"
    ]
    private static let messengers = [
        "com.dingtalk.mac", "com.electron.lark", "com.bytedance.lark", "com.tencent.xinwechat",
        "com.tencent.weworkmac", "com.microsoft.teams", "com.microsoft.teams2", "com.cisco.webex2", "com.tinyspeck.slackmacgap"
    ]
    private static let browsers = [
        "com.google.chrome", "com.microsoft.edgemac", "com.apple.safari", "com.apple.webkit.gpu",
        "org.mozilla.firefox", "com.brave.browser", "company.thebrowser.browser"
    ]
    let client: String
    let input: Bool
    let output: Bool
    let fromHelper: Bool

    static func clientName(_ bundleID: String) -> String? {
        let identifier = bundleID.lowercased().replacingOccurrences(of: "5zsl2cju2t.com.dingtalk.", with: "com.dingtalk.")
        func matches(_ name: String) -> Bool { identifier == name || identifier.hasPrefix(name + ".") }
        if matches("com.dingtalk.mac.tblive") || matches("com.tencent.meeting.transcode") || matches("com.tencent.meeting.transcodebridge") { return nil }
        return conferences.first(where: matches) ?? messengers.first(where: matches) ?? browsers.first(where: matches)
    }

    init?(bundleID: String, input: Bool, output: Bool, fromHelper: Bool = false) {
        guard input || output, let name = Self.clientName(bundleID) else { return nil }
        client = name
        self.input = input
        self.output = output
        self.fromHelper = fromHelper
    }

    func indicatesMeeting(previousClient: String?) -> Bool {
        if input { return true }
        return output && (Self.conferences.contains(client) || (client == previousClient && Self.messengers.contains(client)))
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    static var supported: Bool {
        var property = address(kAudioHardwarePropertyProcessObjectList)
        return AudioObjectHasProperty(AudioObjectID(kAudioObjectSystemObject), &property)
    }

    private static func running(_ process: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
        var flag: UInt32 = 0
        var size = UInt32(MemoryLayout.size(ofValue: flag))
        var property = address(selector)
        return AudioObjectGetPropertyData(process, &property, 0, nil, &size, &flag) == noErr && flag != 0
    }

    static func activeClients() -> [MeetingAudio] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var property = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &property, 0, nil, &size) == noErr, size > 0 else { return [] }
        let stride = MemoryLayout<AudioObjectID>.stride
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / stride)
        guard AudioObjectGetPropertyData(system, &property, 0, nil, &size, &processes) == noErr else { return [] }
        return processes.prefix(Int(size) / stride).compactMap { process in
            let input = running(process, kAudioProcessPropertyIsRunningInput)
            let output = running(process, kAudioProcessPropertyIsRunningOutput)
            guard input || output else { return nil }
            var bundle: Unmanaged<CFString>?
            var bytes = UInt32(MemoryLayout.size(ofValue: bundle))
            var identifier = address(kAudioProcessPropertyBundleID)
            let status = AudioObjectGetPropertyData(process, &identifier, 0, nil, &bytes, &bundle)
            let name = status == noErr ? bundle?.takeRetainedValue() as String? ?? "" : ""
            var pid: pid_t = 0
            var pidProperty = address(kAudioProcessPropertyPID)
            var pidSize = UInt32(MemoryLayout.size(ofValue: pid))
            if AudioObjectGetPropertyData(process, &pidProperty, 0, nil, &pidSize, &pid) == noErr, pid > 0 {
                let identity = DesktopMeetings.audioIdentity(DesktopMeetings.executablePath(pid), bundle: name)
                return MeetingAudio(bundleID: identity.client, input: input, output: output, fromHelper: identity.dedicated)
            }
            return MeetingAudio(bundleID: name, input: input, output: output)
        }
    }
}

struct MeetingState {
    private var client: String?
    private var lastSignal = -Double.infinity
    private var desktopCalls: [MeetingApp: DesktopCallState] = [:]
    private(set) var activeApp: MeetingApp?

    mutating func sample(_ clients: [MeetingAudio], desktop: [MeetingApp: MeetingEvidence], now: Double) -> Bool {
        activeApp = nil
        for app in MeetingApp.allCases {
            if desktopCalls[app, default: DesktopCallState()].sample(desktop[app] ?? MeetingEvidence(), app: app, now: now) {
                if activeApp == nil || desktop[app] != nil { activeApp = app }
            }
        }
        if let match = clients.first(where: { MeetingApp(client: $0.client) == nil && $0.indicatesMeeting(previousClient: client) }) {
            client = match.client
            lastSignal = now
        } else if now - lastSignal >= 8 {
            client = nil
        }
        return activeApp != nil || client != nil
    }
}

@MainActor
final class MeetingMonitor {
    let supported = MeetingAudio.supported
    private var state = MeetingState()
    var appName: String { state.activeApp?.rawValue ?? "" }
    private var reading: Bool?
    private var nextCheck: TimeInterval = 0
    private var pending: Task<Void, Never>?

    func reset() {
        pending?.cancel()
        pending = nil
        state = MeetingState()
        reading = nil
        nextCheck = 0
    }

    func meetingActive() -> Bool? {
        guard supported else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        if pending == nil && now >= nextCheck {
            nextCheck = now + 1.5
            let running = DesktopMeetings.runningClients()
            pending = Task {
                let (clients, desktop) = await Task.detached(priority: .utility) {
                    let streams = MeetingAudio.activeClients()
                    return (streams, DesktopMeetings.observe(running, audio: streams))
                }.value
                guard !Task.isCancelled else { return }
                reading = state.sample(clients, desktop: desktop, now: ProcessInfo.processInfo.systemUptime)
                pending = nil
            }
        }
        return reading
    }
}
