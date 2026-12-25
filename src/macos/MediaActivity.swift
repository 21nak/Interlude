import AppKit
import CoreAudio
import CoreGraphics
import CoreMediaIO
import Darwin
import Foundation
import IOKit.pwr_mgt

struct VideoProcessInfo: Sendable {
    let pid: pid_t
    let parentPID: pid_t
    let bundleID: String
    let executablePath: String
}

struct PowerAssertion: Sendable {
    let pid: pid_t
    let name: String
}

struct VideoEvidenceSnapshot: Sendable {
    let processes: [pid_t: VideoProcessInfo]
    let displayAssertions: [PowerAssertion]
    let audioOutputPIDs: Set<pid_t>
    let audioInputPIDs: Set<pid_t>
    let visibleWindowPIDs: Set<pid_t>

    init(processes: [pid_t: VideoProcessInfo], displayAssertions: [PowerAssertion], audioOutputPIDs: Set<pid_t>, audioInputPIDs: Set<pid_t> = [], visibleWindowPIDs: Set<pid_t>) {
        self.processes = processes
        self.displayAssertions = displayAssertions
        self.audioOutputPIDs = audioOutputPIDs
        self.audioInputPIDs = audioInputPIDs
        self.visibleWindowPIDs = visibleWindowPIDs
    }
}

struct FlowSnapshot: Sendable {
    let typingAge: Double
    let dragAge: Double
    let mouseButtonsDown: Bool

    static func current() -> FlowSnapshot {
        let keyDown = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        let keyUp = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyUp)
        let dragL = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDragged)
        let dragR = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .rightMouseDragged)
        return FlowSnapshot(
            typingAge: min(keyDown, keyUp),
            dragAge: min(dragL, dragR),
            mouseButtonsDown: NSEvent.pressedMouseButtons != 0
        )
    }

    var isTypingOrDragging: Bool {
        typingAge < 2.0 || mouseButtonsDown || dragAge < 1.8
    }

    var isQuietForRelease: Bool {
        !mouseButtonsDown && typingAge >= 1.8 && dragAge >= 1.8
    }
}

struct FlowProtectionState: Sendable {
    static let maxDeferralSeconds: TimeInterval = 90.0
    private(set) var deferredSince: TimeInterval?

    var isDeferring: Bool { deferredSince != nil }

    mutating func reset() {
        deferredSince = nil
    }

    /// Evaluates whether a due scheduled break should wait for the user's typing/dragging flow to pause.
    mutating func shouldDefer(flow: FlowSnapshot, now: TimeInterval) -> Bool {
        if let since = deferredSince {
            if now - since >= Self.maxDeferralSeconds {
                deferredSince = nil
                return false
            }
            if flow.isQuietForRelease {
                deferredSince = nil
                return false
            }
            return true
        }
        if flow.isTypingOrDragging {
            deferredSince = now
            return true
        }
        return false
    }
}

enum ScreenRecordingDetector {
    private static let recorderBundles: [(prefix: String, family: String)] = [
        ("com.apple.screencaptureui", "rec:macos"),
        ("com.apple.screencapture", "rec:macos"),
        ("com.obsproject.obs-studio", "rec:obs"),
        ("com.loom.desktop", "rec:loom"),
        ("pl.maketheweb.cleanshotx", "rec:cleanshot"),
        ("com.timpler.screenstudio", "rec:screenstudio"),
        ("com.wulkano.kap", "rec:kap"),
        ("com.apple.quicktimeplayerx", "rec:quicktime")
    ]

    private static let recorderExecs: [(token: String, family: String)] = [
        ("/usr/sbin/screencapture", "rec:macos"),
        ("/screencaptureui.app/", "rec:macos"),
        ("/obs.app/", "rec:obs"),
        ("/loom.app/", "rec:loom"),
        ("/cleanshot x.app/", "rec:cleanshot"),
        ("/screen studio.app/", "rec:screenstudio"),
        ("/kap.app/", "rec:kap"),
        ("/quicktime player.app/", "rec:quicktime")
    ]

    private static let quickTimeRecordKeywords = ["record", "capture", "screen"]
    private static let nonRecordingKeywords = ["voice input", "dictation", "speech recognition"]

    private static func matchesPrefix(_ id: String, _ prefix: String) -> Bool {
        id == prefix || id.hasPrefix(prefix + ".")
    }

    private static func directFamily(bundleID: String, execPath: String) -> String? {
        let lowerB = bundleID.lowercased()
        let lowerE = execPath.lowercased()
        if lowerB.contains("mira") || lowerE.contains("/mira.app/") || lowerE.contains("/mirasim")
            || lowerB.contains("wetype") || lowerE.contains("/wetype") {
            return nil
        }
        if !lowerB.isEmpty, let hit = recorderBundles.first(where: { matchesPrefix(lowerB, $0.prefix) }) {
            return hit.family
        }
        if !lowerE.isEmpty, let hit = recorderExecs.first(where: { lowerE.contains($0.token) }) {
            return hit.family
        }
        return nil
    }

    private static func resolveFamily(pid: pid_t, processes: [pid_t: VideoProcessInfo]) -> String? {
        var current = pid
        for _ in 0..<4 {
            guard let info = processes[current] else { break }
            let lowerB = info.bundleID.lowercased()
            let lowerE = info.executablePath.lowercased()
            if lowerB.contains("mira") || lowerE.contains("/mira.app/") || lowerB.contains("wetype") || lowerE.contains("/wetype") {
                return nil
            }
            if let family = directFamily(bundleID: info.bundleID, execPath: info.executablePath) {
                return family
            }
            guard info.parentPID > 1, info.parentPID != current else { break }
            current = info.parentPID
        }
        return nil
    }

    /// Requires an ACTIVE recording signal (display-sleep assertion or audio input) on a whitelisted recorder.
    /// Merely keeping OBS/Loom/CleanShot/QuickTime open does NOT trigger.
    static func evaluate(snapshot: VideoEvidenceSnapshot) -> VideoDetectionResult {
        for assertion in snapshot.displayAssertions {
            let lowerName = assertion.name.lowercased()
            if nonRecordingKeywords.contains(where: { lowerName.contains($0) }) { continue }
            guard let family = resolveFamily(pid: assertion.pid, processes: snapshot.processes) else { continue }
            if family == "rec:quicktime" {
                if quickTimeRecordKeywords.contains(where: { lowerName.contains($0) }) {
                    return VideoDetectionResult(active: true, matchedFamily: family)
                }
                continue
            }
            return VideoDetectionResult(active: true, matchedFamily: family)
        }
        for pid in snapshot.audioInputPIDs {
            guard let family = resolveFamily(pid: pid, processes: snapshot.processes) else { continue }
            return VideoDetectionResult(active: true, matchedFamily: family)
        }
        return VideoDetectionResult(active: false, matchedFamily: "")
    }
}

struct VideoDetectionResult: Sendable {
    let active: Bool
    let matchedFamily: String
}

struct MediaDebounceState: Sendable {
    let enterDelay: TimeInterval
    let exitDelay: TimeInterval
    private var activeSince: TimeInterval?
    private var lastActive = -Double.infinity
    private var confirmed = false

    init(enterDelay: TimeInterval, exitDelay: TimeInterval) {
        self.enterDelay = enterDelay
        self.exitDelay = exitDelay
    }

    mutating func sample(_ rawActive: Bool, now: TimeInterval) -> Bool {
        if rawActive {
            lastActive = now
            if !confirmed {
                let start = activeSince ?? now
                activeSince = start
                if now - start >= enterDelay {
                    confirmed = true
                }
            }
        } else {
            activeSince = nil
            if confirmed && now - lastActive >= exitDelay {
                confirmed = false
            }
        }
        return confirmed
    }
}

enum CameraInputDetector {
    /// Stateless CoreMediaIO query (no hot-plug listeners, no camera TCC prompt).
    static func isCameraActive() -> Bool {
        var devicesAddr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var dataSize: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &devicesAddr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else { return false }
        let count = Int(dataSize) / MemoryLayout<CMIODeviceID>.stride
        guard count > 0 else { return false }
        var devices = [CMIODeviceID](repeating: 0, count: count)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &devicesAddr, 0, nil, dataSize, &used, &devices) == noErr else {
            return false
        }
        let actualCount = min(count, Int(used) / MemoryLayout<CMIODeviceID>.stride)
        for device in devices.prefix(actualCount) {
            if hasInputStreams(device) && isDeviceRunningSomewhere(device) {
                return true
            }
        }
        return false
    }

    private static func hasInputStreams(_ device: CMIODeviceID) -> Bool {
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyStreams),
            mScope: CMIOObjectPropertyScope(kCMIODevicePropertyScopeInput),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var size: UInt32 = 0
        return CMIOObjectGetPropertyDataSize(device, &addr, 0, nil, &size) == noErr && size > 0
    }

    private static func isDeviceRunningSomewhere(_ device: CMIODeviceID) -> Bool {
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var running: UInt32 = 0
        var used: UInt32 = 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        return CMIOObjectGetPropertyData(device, &addr, 0, nil, size, &used, &running) == noErr && running != 0
    }
}

enum VideoPlaybackDetector {
    private static let excludedBundlePrefixes = [
        // Pure music / audio / podcast apps (listening to music MUST NOT pause focus)
        "com.apple.music", "com.spotify.client", "com.netease.163music", "com.tencent.qqmusic",
        "com.apple.podcasts", "com.endel.endel", "com.apple.ibooksx", "com.kugou.mac",
        "com.kuwo.mac", "com.tidal.desktop", "com.apple.voicememos",
        // Keep-awake utilities, voice IMEs, resident Electron hubs, video editors
        "com.lightheadsw.caffeine", "com.intelliscapesolutions.caffeine", "com.if.amphetamine",
        "info.marcel-dierkes.keepingyouawake", "com.sindresorhus.lungo",
        "com.tencent.inputmethod.wetype", "com.apple.finalcut",
        "com.blackmagic-design.davinciresolve", "com.adobe.premierepro"
    ]

    private static let excludedExecTokens = [
        "/mira.app/", "/mirasim", "/wetype", "/caffeinate", "/amphetamine.app/",
        "/keepingyouawake.app/", "/caffeine.app/", "/lungo.app/",
        "/final cut pro.app/", "/davinci resolve.app/", "/adobe premiere",
        "/spotify.app/", "/neteasemusic.app/", "/qqmusic.app/", "/music.app/",
        "/podcasts.app/", "/endel.app/", "/tidal.app/", "/kugoumusic.app/", "/kuwomusic.app/"
    ]

    private static let localVideoPlayerBundles: [(prefix: String, family: String)] = [
        ("com.colliderli.iina", "player:iina"),
        ("org.videolan.vlc", "player:vlc"),
        ("com.apple.quicktimeplayerx", "player:quicktime"),
        ("com.firecore.infuse", "player:infuse"),
        ("com.apple.tv", "player:appletv"),
        ("com.movist.movistpro", "player:movist"),
        ("com.movist.movist", "player:movist"),
        ("com.eltima.elmedia6", "player:elmedia"),
        ("com.eltima.elmediaplayer", "player:elmedia"),
        ("io.mpv", "player:mpv"),
        ("com.bilibili.bili", "player:bilibili"),
        ("tv.danmaku.bili", "player:bilibili"),
        ("com.tencent.tenvideo", "player:tenvideo"),
        ("com.iqiyi.player", "player:iqiyi"),
        ("com.youku.mac", "player:youku"),
        ("com.bytedance.douyin.desktop", "player:douyin"),
        ("com.tangerine.omniplayer", "player:omniplayer"),
        ("com.omniplayer", "player:omniplayer"),
        ("tv.plex.desktop", "player:plex"),
        ("tv.plex.player", "player:plex")
    ]

    private static let localVideoPlayerExecs: [(token: String, family: String)] = [
        ("/iina.app/", "player:iina"),
        ("/vlc.app/", "player:vlc"),
        ("/quicktime player.app/", "player:quicktime"),
        ("/infuse.app/", "player:infuse"),
        ("/tv.app/", "player:appletv"),
        ("/movist", "player:movist"),
        ("/elmedia", "player:elmedia"),
        ("/mpv.app/", "player:mpv"),
        ("/bin/mpv", "player:mpv"),
        ("/bilibili.app/", "player:bilibili"),
        ("/tenvideo.app/", "player:tenvideo"),
        ("/iqiyi.app/", "player:iqiyi"),
        ("/youku.app/", "player:youku"),
        ("/douyin.app/", "player:douyin"),
        ("/potplayer", "player:potplayer"),
        ("/omniplayer.app/", "player:omniplayer"),
        ("/plex.app/", "player:plex")
    ]

    private static let browserBundleFamilies: [(prefix: String, family: String)] = [
        ("com.apple.safari", "browser:safari"),
        ("com.apple.webkit.gpu", "browser:safari"),
        ("com.apple.webkit.webcontent", "browser:safari"),
        ("com.google.chrome", "browser:chrome"),
        ("com.microsoft.edgemac", "browser:edge"),
        ("company.thebrowser.browser", "browser:arc"),
        ("com.brave.browser", "browser:brave"),
        ("org.mozilla.firefox", "browser:firefox"),
        ("com.citrolabs.ego.lite", "browser:ego"),
        ("com.citrolabs.ego", "browser:ego"),
        ("company.thebrowser.dia", "browser:dia"),
        ("com.vivaldi.vivaldi", "browser:vivaldi"),
        ("com.operasoftware.opera", "browser:opera"),
        ("org.chromium.chromium", "browser:chromium"),
        ("com.kagi.kagimacos", "browser:orion"),
        ("app.zen-browser.zen", "browser:zen"),
        ("io.github.zen-browser.zen", "browser:zen")
    ]

    private static let browserExecFamilies: [(token: String, family: String)] = [
        ("/safari.app/", "browser:safari"),
        ("/webkit.framework/", "browser:safari"),
        ("/google chrome.app/", "browser:chrome"),
        ("/microsoft edge.app/", "browser:edge"),
        ("/arc.app/", "browser:arc"),
        ("/brave browser.app/", "browser:brave"),
        ("/firefox.app/", "browser:firefox"),
        ("/ego lite.app/", "browser:ego"),
        ("/ego.app/", "browser:ego"),
        ("/dia.app/", "browser:dia"),
        ("/vivaldi.app/", "browser:vivaldi"),
        ("/opera.app/", "browser:opera"),
        ("/chromium.app/", "browser:chromium"),
        ("/orion.app/", "browser:orion"),
        ("/zen browser.app/", "browser:zen"),
        ("/zen.app/", "browser:zen")
    ]

    private static let videoAssertionKeywords = [
        "video wake lock", "playing video", "mediaplayback", "avkit", "webrtc",
        "picture-in-picture", "picture in picture", "fullscreen media", "video"
    ]

    private static let nonVideoAssertionKeywords = [
        "voice input", "dictation", "speech recognition"
    ]

    private static func matchesPrefix(_ identifier: String, _ prefix: String) -> Bool {
        identifier == prefix || identifier.hasPrefix(prefix + ".")
    }

    private static func isExcluded(bundleID: String, execPath: String) -> Bool {
        let lowerBundle = bundleID.lowercased()
        let lowerExec = execPath.lowercased()
        if !lowerBundle.isEmpty && excludedBundlePrefixes.contains(where: { matchesPrefix(lowerBundle, $0) }) {
            return true
        }
        if !lowerExec.isEmpty && excludedExecTokens.contains(where: { lowerExec.contains($0) }) {
            return true
        }
        if lowerBundle.contains("mira") || lowerBundle.contains("wetype") {
            return true
        }
        return false
    }

    private static func directFamily(bundleID: String, execPath: String) -> String? {
        if isExcluded(bundleID: bundleID, execPath: execPath) { return nil }
        let lowerBundle = bundleID.lowercased()
        let lowerExec = execPath.lowercased()
        if !lowerBundle.isEmpty {
            if let hit = localVideoPlayerBundles.first(where: { matchesPrefix(lowerBundle, $0.prefix) }) {
                return hit.family
            }
            if let hit = browserBundleFamilies.first(where: { matchesPrefix(lowerBundle, $0.prefix) }) {
                return hit.family
            }
        }
        if !lowerExec.isEmpty {
            if let hit = localVideoPlayerExecs.first(where: { lowerExec.contains($0.token) }) {
                return hit.family
            }
            if let hit = browserExecFamilies.first(where: { lowerExec.contains($0.token) }) {
                return hit.family
            }
        }
        return nil
    }

    private static func resolveFamily(pid: pid_t, processes: [pid_t: VideoProcessInfo]) -> String? {
        var current = pid
        for _ in 0..<4 {
            guard let info = processes[current] else { break }
            if isExcluded(bundleID: info.bundleID, execPath: info.executablePath) { return nil }
            if let family = directFamily(bundleID: info.bundleID, execPath: info.executablePath) {
                return family
            }
            guard info.parentPID > 1, info.parentPID != current else { break }
            current = info.parentPID
        }
        return nil
    }

    static func isVideoAssertionName(_ name: String) -> Bool {
        let lower = name.lowercased()
        if nonVideoAssertionKeywords.contains(where: { lower.contains($0) }) { return false }
        return videoAssertionKeywords.contains(where: { lower.contains($0) })
    }

    static func evaluate(snapshot: VideoEvidenceSnapshot) -> VideoDetectionResult {
        var visibleFamilies = Set<String>()
        for pid in snapshot.visibleWindowPIDs {
            if let family = resolveFamily(pid: pid, processes: snapshot.processes) {
                visibleFamilies.insert(family)
            }
        }

        var audioFamilies = Set<String>()
        for pid in snapshot.audioOutputPIDs {
            if let family = resolveFamily(pid: pid, processes: snapshot.processes) {
                audioFamilies.insert(family)
            }
        }

        var assertionFamilies = Set<String>()
        var explicitVideoAssertionFamilies = Set<String>()
        for assertion in snapshot.displayAssertions {
            let lowerName = assertion.name.lowercased()
            if nonVideoAssertionKeywords.contains(where: { lowerName.contains($0) }) { continue }
            guard let family = resolveFamily(pid: assertion.pid, processes: snapshot.processes) else { continue }
            assertionFamilies.insert(family)
            if isVideoAssertionName(assertion.name) {
                explicitVideoAssertionFamilies.insert(family)
            }
        }

        // 1. Local video players: display-sleep assertion (covers muted!) OR (audio output + visible window)
        for family in assertionFamilies where family.hasPrefix("player:") {
            return VideoDetectionResult(active: true, matchedFamily: family)
        }
        for family in audioFamilies where family.hasPrefix("player:") && visibleFamilies.contains(family) {
            return VideoDetectionResult(active: true, matchedFamily: family)
        }

        // 2. Browsers: MUST have visible on-screen window AND (video display-sleep assertion OR display-sleep assertion + active audio)
        for family in visibleFamilies where family.hasPrefix("browser:") {
            if explicitVideoAssertionFamilies.contains(family) {
                return VideoDetectionResult(active: true, matchedFamily: family)
            }
            if assertionFamilies.contains(family) && audioFamilies.contains(family) {
                return VideoDetectionResult(active: true, matchedFamily: family)
            }
        }

        return VideoDetectionResult(active: false, matchedFamily: "")
    }

    @MainActor
    static func runningAppInfos() -> [pid_t: VideoProcessInfo] {
        var map: [pid_t: VideoProcessInfo] = [:]
        for app in NSWorkspace.shared.runningApplications {
            let pid = app.processIdentifier
            guard pid > 0 else { continue }
            map[pid] = VideoProcessInfo(
                pid: pid,
                parentPID: parentPID(of: pid),
                bundleID: app.bundleIdentifier ?? "",
                executablePath: app.executableURL?.path ?? ""
            )
        }
        return map
    }

    static func parentPID(of pid: pid_t) -> pid_t {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return 0 }
        return pid_t(info.pbi_ppid)
    }

    private static func enrichProcess(_ pid: pid_t, into map: inout [pid_t: VideoProcessInfo]) {
        var current = pid
        for _ in 0..<4 {
            guard current > 1 else { break }
            if let existing = map[current] {
                if existing.parentPID > 1 && map[existing.parentPID] == nil {
                    current = existing.parentPID
                    continue
                }
                break
            }
            let ppid = parentPID(of: current)
            let exec = DesktopMeetings.executablePath(current)
            map[current] = VideoProcessInfo(pid: current, parentPID: ppid, bundleID: "", executablePath: exec)
            current = ppid
        }
    }

    static func liveDisplayAssertions() -> [PowerAssertion] {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess,
              let assertions = raw?.takeRetainedValue() as? [Int: [[String: Any]]] else { return [] }
        var result: [PowerAssertion] = []
        for (pid, entries) in assertions {
            for entry in entries {
                guard let type = entry[kIOPMAssertionTypeKey] as? String,
                      entry[kIOPMAssertionLevelKey] as? Int != 0,
                      type == kIOPMAssertionTypePreventUserIdleDisplaySleep || type == kIOPMAssertionTypeNoDisplaySleep else {
                    continue
                }
                let name = entry[kIOPMAssertionNameKey] as? String ?? ""
                result.append(PowerAssertion(pid: pid_t(pid), name: name))
            }
        }
        return result
    }

    static func liveAudioProcessPIDs() -> (output: Set<pid_t>, input: Set<pid_t>, bundles: [pid_t: String]) {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var property = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &property, 0, nil, &size) == noErr, size > 0 else {
            return ([], [], [:])
        }
        let stride = MemoryLayout<AudioObjectID>.stride
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / stride)
        guard AudioObjectGetPropertyData(system, &property, 0, nil, &size, &objects) == noErr else {
            return ([], [], [:])
        }
        var outputPIDs = Set<pid_t>()
        var inputPIDs = Set<pid_t>()
        var bundles: [pid_t: String] = [:]
        for obj in objects.prefix(Int(size) / stride) {
            var outFlag: UInt32 = 0
            var outSize = UInt32(MemoryLayout<UInt32>.size)
            var outAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyIsRunningOutput,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let isOut = AudioObjectGetPropertyData(obj, &outAddr, 0, nil, &outSize, &outFlag) == noErr && outFlag != 0

            var inFlag: UInt32 = 0
            var inSize = UInt32(MemoryLayout<UInt32>.size)
            var inAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyIsRunningInput,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let isIn = AudioObjectGetPropertyData(obj, &inAddr, 0, nil, &inSize, &inFlag) == noErr && inFlag != 0
            guard isOut || isIn else { continue }

            var pid: pid_t = 0
            var pidSize = UInt32(MemoryLayout<pid_t>.size)
            var pidAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyPID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            guard AudioObjectGetPropertyData(obj, &pidAddr, 0, nil, &pidSize, &pid) == noErr, pid > 0 else { continue }
            if isOut { outputPIDs.insert(pid) }
            if isIn { inputPIDs.insert(pid) }
            var bundle: Unmanaged<CFString>?
            var bundleSize = UInt32(MemoryLayout.size(ofValue: bundle))
            var bundleAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyBundleID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectGetPropertyData(obj, &bundleAddr, 0, nil, &bundleSize, &bundle) == noErr,
               let id = bundle?.takeRetainedValue() as String?, !id.isEmpty {
                bundles[pid] = id
            }
        }
        return (outputPIDs, inputPIDs, bundles)
    }

    /// Reads ONLY window owner PID, layer, alpha, and frame size — NEVER reads window titles!
    static func liveVisibleWindowPIDs() -> Set<pid_t> {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        let floatingLayer = Int(CGWindowLevelForKey(.floatingWindow))
        var result = Set<pid_t>()
        for window in windows {
            guard let pid = window[kCGWindowOwnerPID as String] as? pid_t,
                  let layer = window[kCGWindowLayer as String] as? Int,
                  layer == 0 || layer == floatingLayer,
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width >= 160, frame.height >= 100 else { continue }
            result.insert(pid)
        }
        return result
    }

    static func captureSnapshot(runningApps: [pid_t: VideoProcessInfo]) -> VideoEvidenceSnapshot {
        var processes = runningApps
        let assertions = liveDisplayAssertions()
        let audio = liveAudioProcessPIDs()
        let windows = liveVisibleWindowPIDs()

        for assertion in assertions { enrichProcess(assertion.pid, into: &processes) }
        for pid in audio.output.union(audio.input) {
            enrichProcess(pid, into: &processes)
            if let existing = processes[pid], existing.bundleID.isEmpty, let id = audio.bundles[pid] {
                processes[pid] = VideoProcessInfo(pid: pid, parentPID: existing.parentPID, bundleID: id, executablePath: existing.executablePath)
            }
        }
        for pid in windows { enrichProcess(pid, into: &processes) }

        return VideoEvidenceSnapshot(
            processes: processes,
            displayAssertions: assertions,
            audioOutputPIDs: audio.output,
            audioInputPIDs: audio.input,
            visibleWindowPIDs: windows
        )
    }
}
