import AppKit
import AVFoundation
import ServiceManagement
import WebKit

private extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

final class Curtain: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class Player: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        if window is Curtain { return true }
        return super.acceptsFirstMouse(for: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           let key = event.charactersIgnoringModifiers,
           let action = ["x": "cut:", "c": "copy:", "v": "paste:", "a": "selectAll:", "z": "undo:"][key],
           NSApp.sendAction(NSSelectorFromString(action), to: nil, from: self) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        menu.removeAllItems()
    }
}

@main
@MainActor
final class Interlude: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private lazy var updates = UpdateChecker(version: version)
    private var relaunching = false
    private let verifying = CommandLine.arguments.contains("--verify")
    private var backgroundLaunch = CommandLine.arguments.contains("--background")
    private var status: NSStatusItem?
    private var main: NSWindow!
    private let panel = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 356, height: 468))
    private let meetingMonitor = MeetingMonitor()
    private var detectScreenRecording = true
    private var detectMeetings = true
    private var detectCamera = true
    private var detectVideo = true
    private var hideInScreenCapture = true
    private var flowProtect = true
    private var flowState = FlowProtectionState()
    private var globalHotkeysEnabled = true
    private var soundPack: SoundPack = .bowl
    private var menuIconState: MenuIconState = .focus
    private var ignoredActivityActive = false
    private var idleMinutes = 5
    private var pauseReason = PauseReason.none
    private var meetingName = ""
    private var manualHold = false
    private var resumeAt: Double = 0
    private var reminderAt: Double = 0
    private var reminderExpiry = Date.distantPast
    private var reminderTotalDuration: TimeInterval = 12.0
    private var reminderHovered = false
    private var reminderDismissing = false
    private var reminderAnimGen = 0
    private var noticeDismissing = false
    private var noticeAnimGen = 0
    private let reminder = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 86), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    private let reminderHost = ReminderHostView(frame: NSRect(x: 0, y: 0, width: 340, height: 86))
    private let reminderPill = ReminderGlassSurface(frame: NSRect(x: 12, y: 12, width: 256, height: 62))
    private let reminderIconWell = ReminderIconWell(frame: NSRect(x: 13, y: 13, width: 36, height: 36))
    private let reminderTitle = NSTextField(wrappingLabelWithString: "")
    private let reminderDetail = NSTextField(labelWithString: "")
    private let reminderPulse = ReminderPulse(frame: NSRect(x: 17, y: 17, width: 28, height: 28))
    private let reminderDismiss = ReminderCheckOrb(frame: NSRect(x: 276, y: 20, width: 46, height: 46))
    private let returnToast = ReturnToastController()
    private let hotkeys = GlobalHotkeys()
    private let soundSynth = SoundSynthesizer()
    private static let screenLock = Notification.Name("com.apple.screenIsLocked")
    private static let wakeEvents: [Notification.Name: Notification.Name] = [
        NSWorkspace.willSleepNotification: NSWorkspace.didWakeNotification,
        NSWorkspace.screensDidSleepNotification: NSWorkspace.screensDidWakeNotification,
        NSWorkspace.sessionDidResignActiveNotification: NSWorkspace.sessionDidBecomeActiveNotification,
        screenLock: Notification.Name("com.apple.screenIsUnlocked")
    ]
    private var pendingWake = Set<Notification.Name>()
    private var sleeping: Bool { !pendingWake.isEmpty }
    private var mirroring = false
    private var outside = false
    private var player: Player!
    private var curtains: [NSWindow] = []
    private var secondary: [RestBackdrop] = []
    private var exitingCurtains: [NSWindow] = []
    private var exitGeneration: UInt64 = 0
    private var pendingRestoreMain = false
    private var pendingExitWorkItem: DispatchWorkItem?
    private var verifyAnimateExit = false
    private var verifyReducedMotionOverride: Bool?
    private var lastExitDuration: TimeInterval = 0
    private var landscapes: [String] = []
    private var landscapeCaptions: [SceneryCaption] = []
    private var trainingDisplay: CGDirectDisplayID?
    private var priorApp: NSRunningApplication?
    private var restoreWindow = false
    private var deadline: Double = 0
    private var lastText = ""
    private var locked = false
    private var compact = false
    private var started = false
    private var lastPulse = Date()
    private var lastCall = Date.distantPast
    private var paused = false
    private var waitingSince: TimeInterval?
    private var waitingDetailOpen = false
    private var inputAfterWake: TimeInterval = 0
    private var secondaryStatus: String {
        waitingSince == nil ? (secondary.first?.hasPhoto == true ? lastText : "间奏 · 休息中     " + lastText) : "休息结束 · 点击空白处或按任意键返回"
    }
    private var previewStep = 0
    private let toast = NSPanel(contentRect: NSRect(origin: .zero, size: NoticeCardHostView.panelSize), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    private let noticeCard = NoticeCardHostView(frame: NSRect(origin: .zero, size: NoticeCardHostView.panelSize))
    private var noticeSeconds = 15
    private var noticeLesson = "远眺放松"
    private var noticeBreakMinutes = 5
    private var noticeSnooze = 5
    private var nextFocus = 0
    private let green = NSColor(srgbRed: 19/255, green: 23/255, blue: 37/255, alpha: 1)
    private var entry: URL { Bundle.main.url(forResource: "index", withExtension: "html")! }

    static func main() {
        let application = NSApplication.shared
        let delegate = Interlude()
        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        backgroundLaunch = backgroundLaunch || Self.isLoginLaunch(event)
        let configuration = WKWebViewConfiguration()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        if verifying { configuration.websiteDataStore = .nonPersistent() }
        configuration.userContentController.addUserScript(
            WKUserScript(source: "window.nativeExitTransition = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        configuration.userContentController.add(self, name: "interlude")
        player = Player(frame: panel.bounds, configuration: configuration)
        player.underPageBackgroundColor = .clear
        player.setValue(false, forKey: "drawsBackground")
        player.navigationDelegate = self
        player.autoresizingMask = [.width, .height]
        main = Curtain(contentRect: player.frame, styleMask: .borderless, backing: .buffered, defer: false)
        main.title = "间奏"
        main.isReleasedWhenClosed = false
        main.backgroundColor = .clear
        main.isOpaque = false
        main.level = .floating
        main.hasShadow = true
        panel.material = .popover
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.state = .active
        panel.wantsLayer = true
        panel.layer?.cornerRadius = 19
        panel.layer?.masksToBounds = true
        main.contentView = panel
        panel.addSubview(player)
        main.center()
        main.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        configureNotice()
        configureReminder()
        returnToast.onUndo = { [weak self] in
            self?.player.evaluateJavaScript("undoSmartIdleReset()")
        }
        applyScreenCaptureStealth()
        hotkeys.onAction = { [weak self] action in
            self?.handleGlobalHotkey(action)
        }
        if !verifying {
            hotkeys.setEnabled(globalHotkeysEnabled)
            updates.didChange = { [weak self] in self?.syncUpdates() }
            updates.prepare = UpdateInstaller.prepare
            let iconName = "InterludeIcon"
            UserDefaults.standard.register(defaults: ["NSStatusItem Preferred Position \(iconName)": 190.0])
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            status = item
            item.autosaveName = iconName
            item.isVisible = true
            if let button = item.button { configureMenuButton(button) }
            if let path = ProcessInfo.processInfo.environment["INTERLUDE_MENU_PNG"] {
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.inspectMenuButton(at: path) }
            }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for (sleep, wake) in Self.wakeEvents {
            for name in [sleep, wake] {
                if sleep == Self.screenLock {
                    DistributedNotificationCenter.default().addObserver(self, selector: #selector(powerChanged), name: name, object: nil, suspensionBehavior: .deliverImmediately)
                } else {
                    NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(powerChanged), name: name, object: nil)
                }
            }
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.modifierFlags.contains(.command) {
                if event.keyCode == 12 { self.quit(); return nil }
                if event.keyCode == 13 && !self.locked { self.hidePanel(); return nil }
            }
            if self.locked && event.keyCode == 53 {
                if self.pauseReason != .sleep && event.timestamp >= self.inputAfterWake {
                    self.player.evaluateJavaScript("handleEscape()")
                }
                return nil
            }
            return event
        }
        let timer = Timer(timeInterval: 0.25, target: self, selector: #selector(update), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        player.loadFileURL(entry, allowingReadAccessTo: entry.deletingLastPathComponent())
        if verifying {
            let limit: Double = ProcessInfo.processInfo.environment["INTERLUDE_VERIFY_DIR"] != nil ? 35 : 15
            DispatchQueue.main.asyncAfter(deadline: .now() + limit) { fatalError("Verification timed out") }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMain()
        return true
    }

    func applicationDidResignActive(_ notification: Notification) {
        if !locked { hidePanel() }
    }

    private func hidePanel() {
        main?.orderOut(nil)
        player?.evaluateJavaScript("if(typeof closePanel==='function')closePanel()")
    }

    @objc private func showMain() {
        guard !verifying else { return }
        if !exitingCurtains.isEmpty { finishPendingUncover(restoreMainIfNeeded: false) }
        NSApp.activate(ignoringOtherApps: true)
        if locked { curtains.first?.makeKeyAndOrderFront(nil); return }
        syncLoginItem()
        position(main)
        main.makeKeyAndOrderFront(nil)
        if toast.isVisible, let frame = screen?.visibleFrame { positionBanner(toast, in: frame) }
    }

    private func position(_ window: NSWindow) {
        if let anchor = status?.button?.window, let bounds = anchor.screen?.visibleFrame {
            let origin = min(bounds.maxX - window.frame.width - 8, max(bounds.minX + 8, anchor.frame.midX - window.frame.width/2))
            window.setFrameTopLeftPoint(NSPoint(x: origin, y: bounds.maxY-3))
        } else {
            window.center()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeys.unregisterAll()
    }

    private func applyScreenCaptureStealth() {
        let mode: NSWindow.SharingType = hideInScreenCapture ? .none : .readOnly
        toast.sharingType = mode
        reminder.sharingType = mode
        returnToast.setHideInScreenCapture(hideInScreenCapture)
    }

    private func handleGlobalHotkey(_ action: GlobalHotkeys.Action) {
        guard started else { return }
        switch action {
        case .togglePanel:
            if locked { showMain() }
            else if main.isVisible { hidePanel() }
            else { showMain() }
        case .toggleBreak:
            flowState.reset()
            hideNotice()
            if locked { skip() }
            else if pauseReason == .none && !mirroring {
                player.evaluateJavaScript("startImmediateBreak()")
            }
        case .togglePause:
            if !locked && pauseReason == .none && !mirroring && !outside {
                hold()
            }
        }
    }

    private func configureMenuButton(_ button: NSButton) {
        button.title = ""
        button.image = MenuIconRenderer.icon(for: menuIconState)
        button.imagePosition = .imageOnly
        button.setAccessibilityLabel("间奏")
        button.toolTip = statusHint
        button.target = self
        button.action = #selector(menuClick)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func updateMenuIcon(_ next: MenuIconState) {
        guard next != menuIconState else { return }
        menuIconState = next
        status?.button?.image = MenuIconRenderer.icon(for: next)
    }

    private var statusHint: String {
        let update = !verifying && updates.state.releaseURL != nil ? "有新版本 \(updates.state.available)" : ""
        return ["间奏", lastText, update, "点按打开，右键显示菜单"].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func installIfReady() {
        guard !relaunching, updates.state.automatic, let work = updates.pending,
              !main.isVisible, !toast.isVisible, !reminder.isVisible, !locked, !mirroring, !pauseReason.isMediaOrMeeting,
              deadline == 0 || deadline > Date().timeIntervalSince1970 * 1000 + Double(noticeSeconds + 15) * 1000 else { return }
        let target = Bundle.main.bundleURL
        guard UpdateInstaller.swap(work, target: target) else { updates.installFailed(); return }
        relaunching = true
        let config = NSWorkspace.OpenConfiguration()
        config.arguments = ["--background"]
        config.createsNewApplicationInstance = true
        config.activates = false
        NSWorkspace.shared.openApplication(at: target, configuration: config) { application, error in
            DispatchQueue.main.async {
                if error != nil || application == nil {
                    self.relaunching = false
                    if UpdateInstaller.swap(work, target: target) { self.updates.installFailed() }
                    else { self.relaunching = true }
                    return
                }
                try? FileManager.default.removeItem(at: work)
                NSApp.terminate(nil)
            }
        }
    }

    private func syncUpdates() {
        guard !verifying, started else { return }
        let state = updates.state
        let info: [String: Any] = ["installed": version, "automatic": state.automatic, "available": state.available,
                                   "checkedAt": state.checkedAt * 1000, "outcome": state.outcome.rawValue, "checking": updates.checking, "phase": updates.phase,
                                   "blockedUntil": state.blockedUntil(at: Date().timeIntervalSince1970) * 1000]
        status?.button?.toolTip = statusHint
        player.callAsyncJavaScript("setUpdateState(info)", arguments: ["info": info], in: nil, in: .page, completionHandler: nil)
    }

    @objc private func checkForUpdates() {
        guard !locked, !verifying else { return }
        showMain()
        player.evaluateJavaScript("showUpdates()")
        updates.check()
    }

    static func allowedExternalURL(_ raw: String) -> URL? {
        guard let url = URL(string: raw),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else { return nil }
        let allowed = ["zh.wikipedia.org", "en.wikipedia.org", "maps.apple.com", "unsplash.com", "images.unsplash.com", "commons.wikimedia.org"]
        return allowed.contains(host) ? url : nil
    }

    @objc private func openRelease() {
        guard !locked, !verifying, let url = updates.state.downloadURL else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func toggleAutomaticChecks() {
        updates.setAutomatic(!updates.state.automatic)
    }

    private static func isLoginLaunch(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem ||
            event.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil
    }

    private static func loginState(_ status: SMAppService.Status) -> String {
        switch status {
        case .enabled: return "on"
        case .requiresApproval: return "approval"
        default: return "off"
        }
    }

    private func syncLoginItem() {
        let state = Self.loginState(SMAppService.mainApp.status)
        player.evaluateJavaScript("updateLoginItem('\(state)')")
    }

    private func setLoginItem(_ enabled: Bool) {
        guard !verifying && !locked else { return }
        let service = SMAppService.mainApp
        defer { syncLoginItem() }
        do {
            if enabled {
                if service.status != .enabled && service.status != .requiresApproval { try service.register() }
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            } else if service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "未能更新开机自启"
            alert.informativeText = "请在系统设置的「登录项与扩展」中检查间奏。\n\(error.localizedDescription)"
            alert.addButton(withTitle: "打开登录项")
            alert.addButton(withTitle: "关闭")
            if alert.runModal() == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
        }
    }

    @objc private func toggleLoginItem() {
        setLoginItem(SMAppService.mainApp.status != .enabled)
    }

    @objc private func removeLoginItem() { setLoginItem(false) }

    @objc private func menuClick() {
        if pauseReason == .idle { update() }
        guard NSApp.currentEvent?.type == .rightMouseUp, let status else {
            if locked { showMain(); return }
            if main.isVisible { hidePanel() } else { showMain() }
            return
        }
        status.menu = buildStatusMenu()
        status.button?.performClick(nil)
        status.menu = nil
    }

    private func buildStatusMenu() -> NSMenu {
        let menu = NSMenu()
        func add(_ label: String, _ selector: Selector, tag: Int = 0, to targetMenu: NSMenu? = nil) {
            let m = targetMenu ?? menu
            let action = m.addItem(withTitle: label, action: selector, keyEquivalent: "")
            action.target = self
            action.tag = tag
        }
        menu.addItem(withTitle: "间奏 · Interlude \(version)", action: nil, keyEquivalent: "")
        add("打开间奏", #selector(showMain))
        if locked {
            add(waitingSince == nil ? "提前结束" : "返回桌面", #selector(skip))
        } else {
            if pauseReason == .none && !mirroring {
                add("立即休息", #selector(start))
                if !outside {
                    let deferItem = menu.addItem(withTitle: "推迟休息", action: nil, keyEquivalent: "")
                    let deferMenu = NSMenu()
                    for m in [1, 5, 15] { add("+\(m) 分钟", #selector(deferFocusAction(_:)), tag: m, to: deferMenu) }
                    deferItem.submenu = deferMenu

                    let adhocItem = menu.addItem(withTitle: "临时休息", action: nil, keyEquivalent: "")
                    let adhocMenu = NSMenu()
                    for m in [1, 2, 5, 10] { add("\(m) 分钟", #selector(adHocBreakAction(_:)), tag: m, to: adhocMenu) }
                    adhocItem.submenu = adhocMenu

                    add(manualHold ? "继续专注" : "暂停专注", #selector(hold))

                    let dndItem = menu.addItem(withTitle: "免打扰", action: nil, keyEquivalent: "")
                    let dndMenu = NSMenu()
                    add("15 分钟", #selector(quietAction(_:)), tag: 15, to: dndMenu)
                    add("30 分钟", #selector(quietAction(_:)), tag: 30, to: dndMenu)
                    add("1 小时", #selector(quietAction(_:)), tag: 60, to: dndMenu)
                    add("2 小时", #selector(quietAction(_:)), tag: 120, to: dndMenu)
                    add("直到手动继续", #selector(quietAction(_:)), tag: 0, to: dndMenu)
                    dndItem.submenu = dndMenu
                }
            } else {
                menu.addItem(withTitle: lastText, action: nil, keyEquivalent: "")
                if pauseReason.isMediaOrMeeting {
                    add("本次忽略（继续计时）", #selector(ignoreActivityAction))
                }
            }
            menu.addItem(.separator())
            let login = SMAppService.mainApp.status
            add(login == .requiresApproval ? "开机自启（待批准）…" : "开机自启", #selector(toggleLoginItem))
            menu.items.last?.state = login == .enabled ? .on : .off
            if login == .requiresApproval { add("移除待批准的登录项", #selector(removeLoginItem)) }
            menu.addItem(.separator())
            if updates.state.releaseURL != nil { add("查看新版 \(updates.state.available)…", #selector(openRelease)) }
            add(updates.checking ? "正在检查更新…" : "检查更新…", #selector(checkForUpdates))
            add("自动检查并安装更新", #selector(toggleAutomaticChecks))
            menu.items.last?.state = updates.state.automatic ? .on : .off
        }
        menu.addItem(.separator())
        add("退出间奏", #selector(quit))
        return menu
    }

    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func start() {
        flowState.reset()
        hideNotice()
        player.evaluateJavaScript("startImmediateBreak()")
    }
    @objc private func deferFocusAction(_ sender: NSMenuItem) {
        flowState.reset()
        hideNotice()
        player.evaluateJavaScript("deferFocus(\(sender.tag))")
    }
    @objc private func adHocBreakAction(_ sender: NSMenuItem) {
        flowState.reset()
        hideNotice()
        player.evaluateJavaScript("startAdHocBreak(\(sender.tag))")
    }
    @objc private func quietAction(_ sender: NSMenuItem) {
        player.evaluateJavaScript("act('quiet\(sender.tag)')")
    }
    @objc private func ignoreActivityAction() {
        player.evaluateJavaScript("ignoreActivity()")
    }
    @objc private func hold() { player.evaluateJavaScript("act('hold')") }
    private func hideNotice(animated: Bool = false, feedback: NoticeCommitFeedback? = nil) {
        noticeCard.dial.stop()
        guard toast.isVisible else {
            noticeDismissing = false
            toast.ignoresMouseEvents = false
            noticeCard.resetCommitState()
            return
        }
        noticeAnimGen &+= 1
        let gen = noticeAnimGen
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        if !animated || verifying {
            noticeDismissing = false
            toast.ignoresMouseEvents = false
            noticeCard.resetCommitState()
            toast.orderOut(nil)
            toast.alphaValue = 1
            return
        }

        noticeDismissing = true
        toast.ignoresMouseEvents = true
        if let feedback {
            noticeCard.applyCommitFeedback(feedback, animated: !reduced)
        }

        let startNow = {
            if case .startNow = feedback { return true }
            return false
        }()
        let holdDelay: TimeInterval = feedback == nil ? 0 : (startNow ? 0.04 : (reduced ? 0.14 : 0.21))
        let exitDuration: TimeInterval = reduced ? 0.16 : (startNow ? 0.18 : 0.22)

        let performExit = { [weak self] in
            guard let self, self.noticeAnimGen == gen else { return }
            let origin = self.toast.frame.origin
            if !reduced {
                GlassMotion.animateTransform(
                    on: self.noticeCard,
                    scale: startNow ? 1.02 : 0.96,
                    duration: exitDuration,
                    timing: GlassMotion.easeDismiss
                )
            }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = exitDuration
                context.timingFunction = GlassMotion.easeDismiss
                self.toast.animator().alphaValue = 0
                if !reduced && !startNow {
                    self.toast.animator().setFrameOrigin(NSPoint(x: origin.x, y: origin.y + 10))
                }
            }, completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self, self.noticeAnimGen == gen else { return }
                    self.noticeDismissing = false
                    self.toast.ignoresMouseEvents = false
                    self.noticeCard.resetCommitState()
                    self.toast.orderOut(nil)
                    self.toast.alphaValue = 1
                }
            })
        }

        if holdDelay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + holdDelay, execute: performExit)
        } else {
            performExit()
        }
    }

    private func declineNotice(minutes: Int) {
        guard !locked, !noticeDismissing, deadline > 0, pauseReason == .none, !mirroring, !outside else { return }
        flowState.reset()
        hideNotice(animated: true, feedback: .snooze(minutes))
        player.evaluateJavaScript("declineNotice(\(Int(deadline)),\(minutes))")
    }

    private func skipNotice() {
        guard !locked, !noticeDismissing, deadline > 0, nextFocus == 0, pauseReason == .none, !mirroring, !outside else { return }
        flowState.reset()
        hideNotice(animated: true, feedback: .skip)
        player.evaluateJavaScript("skipNotice(\(Int(deadline)))")
    }

    private func startNoticeBreak() {
        guard !locked, !noticeDismissing, deadline > 0, pauseReason == .none, !mirroring, !outside else { return }
        flowState.reset()
        hideNotice(animated: true, feedback: .startNow)
        player.evaluateJavaScript("startNoticeBreak(\(Int(deadline)))")
    }
    @objc private func skip() {
        guard locked else { return }
        uncover(animated: true)
        player.evaluateJavaScript("if(session)finish('skip')")
    }
    private func checkRestInput(at uptime: TimeInterval, inactive: TimeInterval) {
        guard !sleeping, pauseReason == .none, let waitingSince, inactive < uptime - max(waitingSince, inputAfterWake) else { return }
        uncover(animated: true)
        player.evaluateJavaScript("returnFromRest()")
    }
    @objc private func powerChanged(_ notification: Notification) {
        let wasSleeping = sleeping
        if let wake = Self.wakeEvents[notification.name] {
            pendingWake.insert(wake)
        } else {
            pendingWake.remove(notification.name)
        }
        guard sleeping != wasSleeping else { return }
        if sleeping {
            meetingMonitor.reset()
            setActivity(.sleep)
        } else {
            if !verifying { updates.schedule() }
            update()
        }
    }

    private func setActivity(_ reason: PauseReason) {
        let appName = reason == .meeting ? meetingMonitor.appName : ""
        guard started, reason != pauseReason || meetingName != appName else { return }
        pauseReason = reason
        meetingName = appName
        let timestamp = Int(Date().timeIntervalSince1970 * 1000)
        deadline = 0
        reminderAt = 0
        hideNotice()
        dismissReminder()
        if locked && reason == .none {
            lastPulse = Date()
            inputAfterWake = ProcessInfo.processInfo.systemUptime + 1.5
            layoutCurtains(on: NSScreen.screens, switching: true)
            if !verifying { curtains.forEach { $0.orderFrontRegardless() } }
        } else if locked && reason != .sleep {
            uncover()
        }
        player.evaluateJavaScript("setActivity('\(reason.rawValue)',\(timestamp),'\(appName)')")
    }

    private func configureNotice() {
        toast.isOpaque = false
        toast.backgroundColor = .clear
        toast.hasShadow = true
        toast.level = .floating
        toast.hidesOnDeactivate = false
        toast.sharingType = .none
        toast.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        toast.setContentSize(NoticeCardHostView.panelSize)
        toast.contentView = noticeCard
        noticeCard.onStartNow = { [weak self] in self?.startNoticeBreak() }
        noticeCard.onSkip = { [weak self] in self?.skipNotice() }
        noticeCard.onSnooze = { [weak self] minutes in self?.declineNotice(minutes: minutes) }
        noticeCard.updateColors()
    }

    private func positionBanner(_ banner: NSPanel, in frame: NSRect) {
        var origin = NSPoint(x: frame.maxX - banner.frame.width - 20, y: frame.maxY - 16)
        let bounds = NSRect(x: origin.x, y: origin.y - banner.frame.height, width: banner.frame.width, height: banner.frame.height)
        if main.isVisible && main.frame.intersects(bounds) {
            if main.frame.minY - 10 >= frame.minY + banner.frame.height {
                origin.y = main.frame.minY - 10
            } else {
                origin.x = max(frame.minX, main.frame.minX - banner.frame.width - 10)
            }
        }
        banner.setFrameTopLeftPoint(origin)
    }

    private var screen: NSScreen? {
        NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
    }

    private func configureReminder() {
        reminder.isOpaque = false
        reminder.backgroundColor = .clear
        reminder.hasShadow = false
        reminder.level = .floating
        reminder.hidesOnDeactivate = false
        reminder.sharingType = .none
        reminder.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        reminderHost.wantsLayer = true
        reminderHost.onHoverChanged = { [weak self] inside in
            guard let self, !self.reminderDismissing else { return }
            self.reminderHovered = inside
            self.reminderPill.updateAppearanceColors(highlighted: inside)
            self.reminderIconWell.update(highlighted: inside)
            if !inside && self.reminder.isVisible {
                self.reminderExpiry = max(self.reminderExpiry, Date().addingTimeInterval(2.0))
            }
        }
        reminderHost.onAppearanceChanged = { [weak self] in self?.updateReminderInk() }
        reminder.contentView = reminderHost

        reminderHost.addSubview(reminderPill)
        reminderPill.addSubview(reminderIconWell)
        reminderPill.addSubview(reminderPulse)

        reminderTitle.font = .systemFont(ofSize: 15, weight: .medium)
        reminderTitle.maximumNumberOfLines = 2
        reminderTitle.lineBreakMode = .byCharWrapping
        reminderPill.addSubview(reminderTitle)

        reminderDetail.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        reminderPill.addSubview(reminderDetail)

        reminderDismiss.target = self
        reminderDismiss.action = #selector(confirmReminder)
        reminderHost.addSubview(reminderDismiss)
        reminder.hasShadow = true
        updateReminderInk()
    }

    private func updateReminderInk(dark explicitDark: Bool? = nil) {
        let dark = explicitDark ?? (reminderHost.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        if dark {
            reminderTitle.textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.96)
            reminderDetail.textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.62)
        } else {
            reminderTitle.textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.94)
            reminderDetail.textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.58)
        }
        reminderPill.updateAppearanceColors(highlighted: reminderHovered, dark: dark)
        reminderIconWell.update(dark: dark, highlighted: reminderHovered)
        reminderDismiss.updateInk(dark: dark)
        reminderPulse.forcedDark = explicitDark
        reminderPulse.needsDisplay = true
    }

    @objc private func confirmReminder() {
        guard !reminderDismissing else { return }
        reminderHovered = false
        reminderPulse.stop()
        soundSynth.stop()
        if verifying || !reminder.isVisible {
            dismissReminder()
            return
        }
        reminderDismissing = true
        reminder.ignoresMouseEvents = true
        reminderAnimGen &+= 1
        let gen = reminderAnimGen
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        // Apple Design confirm-commit beat: orb polarity flip + spring pop + concentric ring + pill acknowledge
        reminderDismiss.triggerConfirmFeedback()
        reminderDetail.stringValue = "已收到"
        reminderPill.setProgress(1.0, animated: !reduced)
        if !reduced {
            GlassMotion.animateTransform(on: reminderPill, scale: 0.985, duration: 0.14, timing: GlassMotion.easeOut)
        }

        let holdDelay: TimeInterval = reduced ? 0.12 : 0.17
        let exitDuration: TimeInterval = reduced ? 0.16 : 0.22
        DispatchQueue.main.asyncAfter(deadline: .now() + holdDelay) { [weak self] in
            guard let self, self.reminderAnimGen == gen else { return }
            self.glideOutReminder(gen: gen, duration: exitDuration, reduced: reduced)
        }
    }

    @objc private func dismissReminder() {
        reminderHovered = false
        reminderPulse.stop()
        soundSynth.stop()
        guard reminder.isVisible else {
            reminderDismissing = false
            reminder.ignoresMouseEvents = false
            reminderDismiss.resetState()
            return
        }
        reminderAnimGen &+= 1
        let gen = reminderAnimGen
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if verifying {
            reminderDismissing = false
            reminder.ignoresMouseEvents = false
            reminderDismiss.resetState()
            GlassMotion.resetTransform(on: reminderPill)
            GlassMotion.resetTransform(on: reminderHost)
            reminder.orderOut(nil)
            reminder.alphaValue = 1
            return
        }
        reminderDismissing = true
        reminder.ignoresMouseEvents = true
        glideOutReminder(gen: gen, duration: reduced ? 0.16 : 0.26, reduced: reduced)
    }

    private func glideOutReminder(gen: Int, duration: TimeInterval, reduced: Bool) {
        let origin = reminder.frame.origin
        if !reduced {
            GlassMotion.animateTransform(on: reminderHost, scale: 0.96, duration: duration, timing: GlassMotion.easeDismiss)
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            context.timingFunction = GlassMotion.easeDismiss
            reminder.animator().alphaValue = 0
            if !reduced {
                reminder.animator().setFrameOrigin(NSPoint(x: origin.x, y: origin.y + 10))
            }
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.reminderAnimGen == gen else { return }
                self.reminderDismissing = false
                self.reminder.ignoresMouseEvents = false
                self.reminderDismiss.resetState()
                GlassMotion.resetTransform(on: self.reminderPill)
                GlassMotion.resetTransform(on: self.reminderHost)
                self.reminder.orderOut(nil)
                self.reminder.alphaValue = 1
            }
        })
    }

    private func layoutReminderBanner(text: String, detail: String, kind: ReminderGlyphKind, dark: Bool? = nil) {
        reminderTitle.stringValue = text
        reminderDetail.stringValue = detail
        reminderTitle.preferredMaxLayoutWidth = 204
        let titleSize = reminderTitle.fittingSize
        let titleHeight = min(42, ceil(titleSize.height))
        let detailHeight: CGFloat = 16
        let detailWidth = ceil(reminderDetail.fittingSize.width)
        let textWidth = max(min(204, ceil(titleSize.width)), detailWidth)
        let pillWidth = max(226, min(296, 64 + textWidth + 22))
        let contentHeight = titleHeight + 3 + detailHeight
        let pillHeight = max(62, contentHeight + 24)
        let pad: CGFloat = 12
        let orbSize: CGFloat = 46
        let gap: CGFloat = 8
        let totalWidth = pad * 2 + pillWidth + gap + orbSize
        let totalHeight = pad * 2 + pillHeight

        reminder.setContentSize(NSSize(width: totalWidth, height: totalHeight))
        reminderHost.frame = NSRect(x: 0, y: 0, width: totalWidth, height: totalHeight)
        reminderPill.frame = NSRect(x: pad, y: pad, width: pillWidth, height: pillHeight)
        reminderPill.cornerRadiusValue = min(31, pillHeight / 2)
        let wellSize: CGFloat = 36
        reminderIconWell.frame = NSRect(x: 14, y: round((pillHeight - wellSize) / 2), width: wellSize, height: wellSize)
        reminderPulse.frame = NSRect(x: 18, y: round((pillHeight - 28) / 2), width: 28, height: 28)
        let textBottom = round((pillHeight - contentHeight) / 2) + 1
        let textX: CGFloat = 62
        let availTextW = pillWidth - textX - 18
        reminderDetail.frame = NSRect(x: textX, y: textBottom, width: availTextW, height: detailHeight)
        reminderTitle.frame = NSRect(x: textX, y: textBottom + detailHeight + 3, width: availTextW, height: titleHeight)
        reminderDismiss.frame = NSRect(x: pad + pillWidth + gap, y: pad + round((pillHeight - orbSize) / 2), width: orbSize, height: orbSize)
        updateReminderInk(dark: dark)
        reminderHost.layoutSubtreeIfNeeded()
    }

    private func renderReminderForCapture(text: String, minutes: Int, kind: ReminderGlyphKind, dark: Bool, confirmed: Bool) -> NSBitmapImageRep? {
        reminderHost.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        reminderHovered = false
        reminderDismiss.resetState()
        GlassMotion.resetTransform(on: reminderPill)
        GlassMotion.resetTransform(on: reminderHost)
        layoutReminderBanner(text: text, detail: confirmed ? "已收到" : "每 \(minutes) 分钟", kind: kind, dark: dark)
        reminderPulse.start(kind: kind, reducedMotion: true)
        reminderPulse.forcedDark = dark
        reminderPill.setProgress(confirmed ? 1.0 : 0.72, animated: false)
        if confirmed {
            reminderDismiss.triggerConfirmFeedback(dark: dark)
        }
        reminderHost.layoutSubtreeIfNeeded()
        guard let bmp = reminderHost.bitmapImageRepForCachingDisplay(in: reminderHost.bounds) else { return nil }
        reminderHost.cacheDisplay(in: reminderHost.bounds, to: bmp)
        reminderDismiss.resetState()
        reminderPulse.forcedDark = nil
        reminderHost.appearance = nil
        return bmp
    }

    private func showReminder(_ data: [String: Any]) {
        guard let text = data["text"] as? String, !text.isEmpty, let minutes = data["minutes"] as? Int,
              !locked, !mirroring, !sleeping, !toast.isVisible, let frame = screen?.visibleFrame else { return }
        let preview = data["preview"] as? Bool == true
        guard preview || (pauseReason == .none && !outside && reminderAt > 0) else { return }
        let displayText = String(text.prefix(24))
        let kind = ReminderGlyphKind.resolve(kind: data["icon"] as? String, text: displayText)

        reminderAnimGen &+= 1
        let gen = reminderAnimGen
        reminderDismissing = false
        reminderHovered = false
        reminder.ignoresMouseEvents = false
        reminderDismiss.resetState()
        GlassMotion.resetTransform(on: reminderPill)
        GlassMotion.resetTransform(on: reminderHost)

        layoutReminderBanner(text: displayText, detail: "\(preview ? "预览 · " : "")每 \(minutes) 分钟", kind: kind)
        positionBanner(reminder, in: frame)
        reminderTotalDuration = preview ? 4 : 12
        reminderExpiry = Date().addingTimeInterval(reminderTotalDuration)
        reminderPill.setProgress(1.0, animated: false)
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !verifying {
            if reduced {
                reminder.alphaValue = 1
                reminderDismiss.alphaValue = 1
                reminder.orderFrontRegardless()
            } else {
                let targetFrame = reminder.frame
                reminder.setFrameOrigin(NSPoint(x: targetFrame.origin.x, y: targetFrame.origin.y + 10))
                reminder.alphaValue = 0
                reminderDismiss.alphaValue = 0
                GlassMotion.animateTransform(on: reminderPill, scale: 0.94, duration: 0)
                GlassMotion.animateTransform(on: reminderDismiss, scale: 0.86, tx: -6, duration: 0)
                reminder.orderFrontRegardless()
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.32
                    context.timingFunction = GlassMotion.easeOut
                    reminder.animator().alphaValue = 1
                    reminder.animator().setFrameOrigin(targetFrame.origin)
                }
                GlassMotion.animateTransform(on: reminderPill, scale: 1.0, duration: 0.32, timing: GlassMotion.easeOut)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.045) { [weak self] in
                    guard let self, self.reminderAnimGen == gen, !self.reminderDismissing else { return }
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.26
                        ctx.timingFunction = GlassMotion.easeOut
                        self.reminderDismiss.animator().alphaValue = 1
                    }
                    GlassMotion.animateTransform(on: self.reminderDismiss, scale: 1.0, tx: 0, duration: 0.28, timing: GlassMotion.easeOut)
                }
            }
        }
        reminderPulse.start(kind: kind, reducedMotion: reduced)
        let volume = min(100, max(0, data["volume"] as? Int ?? 0))
        let pack = SoundPack.resolve(data["soundPack"] as? String ?? soundPack.rawValue)
        soundSynth.stop()
        if volume > 0 {
            soundSynth.play(pack: pack, volume: verifying ? 0.0001 : Float(volume) / 100)
        }
    }

    private func display(_ label: String) {
        guard label != lastText else { return }
        lastText = label
        status?.button?.toolTip = statusHint
    }

    private func pauseDisplayLabel(for reason: PauseReason) -> String {
        switch reason {
        case .recording: return "录屏/共享中 · 计时已暂停"
        case .meeting:   return "\(meetingName)会议中 · 计时已暂停"
        case .camera:    return "视频输入中 · 计时已暂停"
        case .video:     return "视频播放中 · 计时已暂停"
        default:         return "离席中 · 计时已暂停"
        }
    }

    @objc private func update() {
        if sleeping { return }
        if reminder.isVisible && !reminderDismissing && !reminderHovered {
            let left = reminderExpiry.timeIntervalSinceNow
            if left <= 0 {
                dismissReminder()
            } else {
                reminderPill.setProgress(CGFloat(left / max(1, reminderTotalDuration)), animated: true)
            }
        }
        returnToast.tickExpiry()
        if !verifying && started {
            guard let sample = meetingMonitor.sampleActivity(detectRecording: detectScreenRecording, detectMeetings: detectMeetings, detectCamera: detectCamera, detectVideo: detectVideo) else { return }
            let rawMedia = sample.recording || sample.meeting || sample.camera || sample.video
            if !rawMedia { ignoredActivityActive = false }
            let effRec = ignoredActivityActive ? false : sample.recording
            let effMeeting = ignoredActivityActive ? false : sample.meeting
            let effCamera = ignoredActivityActive ? false : sample.camera
            let effVideo = ignoredActivityActive ? false : sample.video
            let inactive = idleMinutes > 0 && !locked ? PauseReason.inactiveSeconds : 0
            let reason = PauseReason.current(recording: effRec, meeting: effMeeting, camera: effCamera, video: effVideo, idleMinutes: idleMinutes, inactiveSeconds: inactive, training: locked)
            if reason != .none { setActivity(reason) }
            let mirrored = CGDisplayIsInMirrorSet(CGMainDisplayID()) != 0 || NSScreen.screens.contains { monitor in
                guard let identifier = monitor.displayID else { return false }
                return CGDisplayIsInMirrorSet(identifier) != 0
            }
            if mirroring != mirrored {
                mirroring = mirrored
                dismissReminder()
                if mirrored && locked { skip() }
                player.evaluateJavaScript("projecting(\(mirrored))")
            }
            if mirrored && !locked { display("投屏中"); hideNotice(); updateMenuIcon(.paused); return }
            if reason == .none { setActivity(.none) }
            installIfReady()
        }
        if locked {
            updateMenuIcon(paused ? .paused : .focus)
            if waitingSince != nil {
                if !verifying && !waitingDetailOpen {
                    let onPrimaryFullscreen = !compact && (curtains.first?.frame.contains(NSEvent.mouseLocation) == true)
                    let inactive = onPrimaryFullscreen ? PauseReason.keyInactiveSeconds : PauseReason.actionInactiveSeconds
                    checkRestInput(at: ProcessInfo.processInfo.systemUptime, inactive: inactive)
                }
            } else if !paused && Date().timeIntervalSince(lastPulse) > 8 { skip() }
            return
        }
        guard started else { return }
        if resumeAt > 0 && Date().timeIntervalSince1970 * 1000 >= resumeAt {
            resumeAt = 0
            player.evaluateJavaScript("tick(true)")
        }
        if outside {
            flowState.reset()
            hideNotice()
            display("下班")
            updateMenuIcon(.outside)
            if Date().timeIntervalSince(lastCall) > 10 {
                lastCall = Date()
                player.evaluateJavaScript("tick(true)")
            }
            return
        }
        if pauseReason != .none {
            flowState.reset()
            hideNotice()
            display(pauseDisplayLabel(for: pauseReason))
            updateMenuIcon(.paused)
            return
        }
        let seconds = max(0, Int(ceil(deadline/1000 - Date().timeIntervalSince1970)))
        display(deadline == 0 ? "暂停" : String(format: "%02d:%02d", seconds/60, seconds%60))

        // #1 Flow Protection: if regular break hits 0 while user is typing or dragging, gently wait until hands pause
        if deadline > 0 && seconds == 0 && nextFocus == 0 && flowProtect && !verifying {
            if flowState.shouldDefer(flow: FlowSnapshot.current(), now: ProcessInfo.processInfo.systemUptime) {
                if let frame = screen?.visibleFrame {
                    let wasVisible = toast.isVisible && !noticeDismissing
                    if noticeDismissing {
                        noticeAnimGen &+= 1
                        noticeDismissing = false
                        toast.ignoresMouseEvents = false
                        noticeCard.resetCommitState()
                    }
                    noticeCard.configure(seconds: 0, total: noticeSeconds, lesson: noticeLesson, breakMinutes: noticeBreakMinutes, nextFocus: 0, snooze: noticeSnooze, animated: wasVisible, flowWaiting: true)
                    if !wasVisible {
                        noticeCard.updateColors()
                        positionBanner(toast, in: frame)
                        toast.alphaValue = 1
                        toast.orderFrontRegardless()
                    }
                }
                updateMenuIcon(.notice)
                return
            }
        }

        if seconds > 0 && seconds <= noticeSeconds, let frame = screen?.visibleFrame {
            flowState.reset()
            let wasVisible = toast.isVisible && !noticeDismissing
            if noticeDismissing {
                noticeAnimGen &+= 1
                noticeDismissing = false
                toast.ignoresMouseEvents = false
                noticeCard.resetCommitState()
            }
            noticeCard.configure(
                seconds: seconds,
                total: noticeSeconds,
                lesson: noticeLesson,
                breakMinutes: noticeBreakMinutes,
                nextFocus: nextFocus,
                snooze: noticeSnooze,
                animated: wasVisible,
                flowWaiting: false
            )
            if !wasVisible && !verifying {
                if reminder.isVisible { dismissReminder() }
                if returnToast.isVisible { returnToast.dismiss() }
                noticeCard.resetCommitState()
                noticeCard.updateColors()
                positionBanner(toast, in: frame)
                let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                if reduced {
                    toast.alphaValue = 1
                    toast.orderFrontRegardless()
                } else {
                    let targetFrame = toast.frame
                    toast.setFrameOrigin(NSPoint(x: targetFrame.origin.x, y: targetFrame.origin.y + 10))
                    toast.alphaValue = 0
                    GlassMotion.animateTransform(on: noticeCard, scale: 0.95, duration: 0)
                    toast.orderFrontRegardless()
                    NSAnimationContext.runAnimationGroup { context in
                        context.duration = 0.30
                        context.timingFunction = GlassMotion.easeOut
                        toast.animator().alphaValue = 1
                        toast.animator().setFrameOrigin(targetFrame.origin)
                    }
                    GlassMotion.animateTransform(on: noticeCard, scale: 1.0, duration: 0.30, timing: GlassMotion.easeOut)
                }
            }
            updateMenuIcon(.notice)
        } else {
            flowState.reset()
            if !noticeDismissing { hideNotice() }
            updateMenuIcon(manualHold || deadline == 0 ? .paused : .focus)
        }
        let reminderDue = reminderAt > 0 && Date().timeIntervalSince1970 * 1000 >= reminderAt && (deadline == 0 || seconds > noticeSeconds + 12)
        if (reminderDue || (deadline > 0 && seconds == 0)) && Date().timeIntervalSince(lastCall) > 1 {
            lastCall = Date()
            player.evaluateJavaScript("tick(true)")
        }
    }

    private func cover(compact: Bool) {
        guard !locked else { return }
        if !exitingCurtains.isEmpty { finishPendingUncover(restoreMainIfNeeded: false) }
        guard pauseReason == .none && !sleeping && !mirroring else {
            player.evaluateJavaScript("if(session)finish('skip')")
            return
        }
        locked = true
        self.compact = compact
        paused = false
        deadline = 0
        lastPulse = Date()
        hideNotice()
        dismissReminder()
        priorApp = NSWorkspace.shared.frontmostApplication
        restoreWindow = main.isVisible && !main.isMiniaturized && NSApp.isActive
        main.orderOut(nil)
        player.removeFromSuperview()
        layoutCurtains(on: NSScreen.screens)
    }

    private func trainingFrame(on monitor: NSScreen) -> NSRect {
        guard compact else { return monitor.frame }
        let area = monitor.visibleFrame
        let width = min(320, area.width)
        let height = min(352, area.height)
        return NSRect(x: max(area.minX, area.maxX - width - 16), y: min(area.minY + 16, area.maxY - height), width: width, height: height)
    }

    private func layoutCurtains(on monitors: [NSScreen], switching: Bool = false) {
        let entering = curtains.isEmpty
        let current = trainingDisplay.flatMap { identifier in monitors.first { $0.displayID == identifier } }
        let mouse = NSEvent.mouseLocation
        guard let primary = current ?? monitors.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? monitors.first else {
            if entering { skip() }
            return
        }
        trainingDisplay = primary.displayID
        let screens = compact ? [primary] : [primary] + monitors.filter { $0 !== primary }
        for (index, monitor) in screens.enumerated() {
            let frame = trainingFrame(on: monitor)
            if index < curtains.count {
                let window = curtains[index]
                if window.frame != frame {
                    window.setFrame(frame, display: false)
                }
                continue
            }
            let window = Curtain(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.backgroundColor = green
            window.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.setFrame(frame, display: false)
            window.hasShadow = false
            if index == 0 {
                window.contentView = player
                player.frame = NSRect(origin: .zero, size: frame.size)
                configureTrainingWindow(window)
            } else {
                let backdrop = RestBackdrop(frame: NSRect(origin: .zero, size: frame.size))
                backdrop.countdown.stringValue = entering ? "间奏 · 休息中" : secondaryStatus
                if landscapes.indices.contains(index) {
                    let cap = landscapeCaptions.indices.contains(index) ? landscapeCaptions[index] : nil
                    backdrop.display(landscapes[index], caption: cap)
                }
                window.contentView = backdrop
                secondary.append(backdrop)
            }
            curtains.append(window)
            if !verifying && entering {
                let reduced = verifyReducedMotionOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                if compact {
                    let dur: TimeInterval = reduced ? 0.20 : 0.28
                    let targetOrigin = frame.origin
                    if !reduced { window.setFrameOrigin(NSPoint(x: targetOrigin.x, y: targetOrigin.y - 8)) }
                    window.alphaValue = 0
                    window.orderFrontRegardless()
                    if !reduced, index == 0, let layer = player.layer {
                        let anim = CABasicAnimation(keyPath: "transform")
                        anim.fromValue = NSValue(caTransform3D: Self.anchoredScaleTransform(0.95, anchor: CGPoint(x: frame.width, y: 0)))
                        anim.toValue = NSValue(caTransform3D: CATransform3DIdentity)
                        anim.duration = dur
                        anim.timingFunction = timing
                        layer.add(anim, forKey: "enterScale")
                    }
                    NSAnimationContext.runAnimationGroup { context in
                        context.duration = dur
                        context.timingFunction = timing
                        window.animator().alphaValue = 1
                        if !reduced { window.animator().setFrameOrigin(targetOrigin) }
                    }
                } else {
                    let dur: TimeInterval = reduced ? 0.20 : 0.46
                    window.alphaValue = 0
                    window.orderFrontRegardless()
                    if !reduced, index == 0, let layer = player.layer {
                        let anim = CABasicAnimation(keyPath: "transform")
                        anim.fromValue = NSValue(caTransform3D: Self.anchoredScaleTransform(1.028, anchor: CGPoint(x: frame.width * 0.5, y: frame.height * 0.5)))
                        anim.toValue = NSValue(caTransform3D: CATransform3DIdentity)
                        anim.duration = dur
                        anim.timingFunction = timing
                        layer.add(anim, forKey: "enterScale")
                    }
                    if let backdrop = window.contentView as? RestBackdrop {
                        backdrop.animateEnter(reducedMotion: reduced, duration: dur)
                    }
                    NSAnimationContext.runAnimationGroup { context in
                        context.duration = dur
                        context.timingFunction = timing
                        window.animator().alphaValue = 1
                    }
                }
            } else if !verifying {
                window.orderFrontRegardless()
            }
        }
        while curtains.count > screens.count {
            curtains.removeLast().orderOut(nil)
            secondary.removeLast()
        }
        if switching, let window = curtains.first { configureTrainingWindow(window) }
        if !verifying && !compact && (entering || switching) {
            NSApp.activate(ignoringOtherApps: true)
            curtains.first?.makeKeyAndOrderFront(nil)
            curtains.first?.makeFirstResponder(player)
        }
    }

    private static func anchoredScaleTransform(_ scale: CGFloat, anchor: CGPoint) -> CATransform3D {
        var t = CATransform3DIdentity
        t = CATransform3DTranslate(t, anchor.x, anchor.y, 0)
        t = CATransform3DScale(t, scale, scale, 1)
        t = CATransform3DTranslate(t, -anchor.x, -anchor.y, 0)
        return t
    }

    private func configureTrainingWindow(_ window: NSWindow) {
        window.level = compact ? .floating : NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        window.isOpaque = !compact
        window.backgroundColor = compact ? .clear : green
        window.hasShadow = compact
        player.wantsLayer = true
        player.layer?.cornerRadius = compact ? 17 : 0
        player.layer?.masksToBounds = compact
    }

    private func clearCurtains() {
        trainingDisplay = nil
        waitingDetailOpen = false
        curtains.first?.contentView = nil
        curtains.forEach { $0.orderOut(nil) }
        curtains.removeAll()
        secondary.removeAll()
        landscapes.removeAll()
        landscapeCaptions.removeAll()
    }

    private func finishPendingUncover(restoreMainIfNeeded: Bool = true) {
        pendingExitWorkItem?.cancel()
        pendingExitWorkItem = nil
        exitGeneration &+= 1
        let shouldRestore = restoreMainIfNeeded && pendingRestoreMain
        pendingRestoreMain = false
        if !exitingCurtains.isEmpty {
            exitingCurtains.first?.contentView = nil
            for window in exitingCurtains {
                if let backdrop = window.contentView as? RestBackdrop { backdrop.loading?.cancel() }
                window.orderOut(nil)
                window.alphaValue = 1
                window.ignoresMouseEvents = false
            }
            exitingCurtains.removeAll()
        }
        if !locked && player.superview !== panel {
            player.layer?.transform = CATransform3DIdentity
            player.layer?.cornerRadius = 0
            player.layer?.masksToBounds = false
            player.frame = panel.bounds
            panel.addSubview(player)
        }
        player.evaluateJavaScript("if(typeof finalizeUnlock==='function')finalizeUnlock()")
        if shouldRestore && !verifying && pauseReason == .none && !locked {
            showMain()
        }
        priorApp = nil
    }

    @objc private func screensChanged() {
        guard !sleeping else { return }
        update()
        guard locked else { return }
        layoutCurtains(on: NSScreen.screens)
    }

    private func uncover(animated: Bool = true, openingExternal: Bool = false) {
        guard locked else { return }
        locked = false
        waitingSince = nil
        waitingDetailOpen = false
        inputAfterWake = 0
        let wasCompact = compact
        compact = false
        trainingDisplay = nil
        let departing = curtains
        let departingSecondary = secondary
        curtains.removeAll()
        secondary.removeAll()
        landscapes.removeAll()
        landscapeCaptions.removeAll()

        // Apple Design §1 & §3: Frame 0 click-through + immediate focus handoff back to workspace
        for window in departing {
            window.ignoresMouseEvents = true
        }
        let shouldRestoreMain = !openingExternal && restoreWindow && (!wasCompact || NSApp.isActive)
        if !openingExternal && !verifying && pauseReason == .none && !shouldRestoreMain {
            if NSApp.isActive && priorApp?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                priorApp?.activate(options: [])
            }
        }

        let shouldAnimate = animated && (!verifying || verifyAnimateExit) && !departing.isEmpty
        if !shouldAnimate {
            lastExitDuration = 0
            exitingCurtains = departing
            pendingRestoreMain = shouldRestoreMain
            finishPendingUncover(restoreMainIfNeeded: true)
            return
        }

        if !exitingCurtains.isEmpty { finishPendingUncover(restoreMainIfNeeded: false) }
        exitGeneration &+= 1
        let gen = exitGeneration
        exitingCurtains = departing
        pendingRestoreMain = shouldRestoreMain

        let reduced = verifyReducedMotionOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let duration: TimeInterval = reduced ? 0.20 : (wasCompact ? 0.28 : 0.44)
        lastExitDuration = duration
        let exhaleTiming = reduced
            ? CAMediaTimingFunction(name: .easeInEaseOut)
            : CAMediaTimingFunction(controlPoints: 0.36, 0.0, 0.22, 1.0)

        // Ensure WebView triggers its layered "soft exhale" dissolve even when exit is native-initiated
        player.evaluateJavaScript("if(document.body.classList.contains('locked'))document.body.classList.add('exiting')")

        for backdrop in departingSecondary {
            backdrop.animateExit(reducedMotion: reduced, duration: duration)
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = exhaleTiming
            for window in departing {
                window.animator().alphaValue = 0
                if wasCompact && !reduced {
                    var target = window.frame.origin
                    target.y -= 8
                    window.animator().setFrameOrigin(target)
                }
            }
        }

        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self, self.exitGeneration == gen else { return }
                self.finishPendingUncover(restoreMainIfNeeded: true)
            }
        }
        pendingExitWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.02, execute: work)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let data = message.body as? [String: Any], let command = data["command"] as? String else { return }
        switch command {
        case "schedule":
            let firstLaunch = !started
            started = true
            let rec = data["detectScreenRecording"] as? Bool ?? true
            let detect = data["detectMeetings"] as? Bool ?? true
            let cam = data["detectCamera"] as? Bool ?? true
            let vid = data["detectVideo"] as? Bool ?? true
            if rec != detectScreenRecording || detect != detectMeetings || cam != detectCamera || vid != detectVideo {
                meetingMonitor.reset()
                ignoredActivityActive = false
            }
            detectScreenRecording = rec
            detectMeetings = detect
            detectCamera = cam
            detectVideo = vid
            let stealth = data["hideInScreenCapture"] as? Bool ?? true
            if stealth != hideInScreenCapture {
                hideInScreenCapture = stealth
                applyScreenCaptureStealth()
            }
            flowProtect = data["flowProtect"] as? Bool ?? true
            let hk = data["globalHotkeys"] as? Bool ?? true
            if hk != globalHotkeysEnabled {
                globalHotkeysEnabled = hk
                if !verifying { hotkeys.setEnabled(hk) }
            }
            soundPack = SoundPack.resolve(data["soundPack"] as? String)
            idleMinutes = min(60, max(0, data["idleMinutes"] as? Int ?? 5))
            manualHold = data["manualHold"] as? Bool ?? false
            if firstLaunch && !meetingMonitor.supported { player.evaluateJavaScript("meetingAvailable=false") }
            deadline = data["deadline"] as? Double ?? 0
            reminderAt = data["reminderAt"] as? Double ?? 0
            if reminderAt == 0 && reminder.isVisible { dismissReminder() }
            resumeAt = data["meetingUntil"] as? Double ?? 0
            outside = data["outside"] as? Bool ?? false
            noticeSeconds = data["notice"] as? Int ?? 15
            noticeBreakMinutes = data["breakMinutes"] as? Int ?? 5
            noticeLesson = data["lesson"] as? String ?? "准备休息一下"
            noticeSnooze = data["snooze"] as? Int ?? 5
            nextFocus = data["nextFocus"] as? Int ?? 0
            update()
            if firstLaunch && !verifying {
                syncUpdates()
                updates.schedule()
                if !locked && !backgroundLaunch { showMain() }
            }
        case "idleReset":
            let mins = max(1, data["awayMinutes"] as? Int ?? 5)
            if let frame = screen?.visibleFrame {
                returnToast.show(awayMinutes: mins, in: frame, positioner: { [weak self] panel, bounds in
                    self?.positionBanner(panel, in: bounds)
                }, verifying: verifying)
            }
        case "ignoreActivity":
            if pauseReason.isMediaOrMeeting {
                ignoredActivityActive = true
                pauseReason = .none
                meetingName = ""
                update()
            }
        case "openExternal":
            guard message.webView?.url?.standardizedFileURL == entry.standardizedFileURL else { return }
            var urls: [URL] = []
            var seen = Set<String>()
            if let list = data["urls"] as? [String] {
                for raw in list {
                    if let url = Self.allowedExternalURL(raw), seen.insert(url.absoluteString).inserted {
                        urls.append(url)
                        if urls.count >= 8 { break }
                    }
                }
            } else if let raw = data["url"] as? String, let url = Self.allowedExternalURL(raw) {
                urls = [url]
            }
            guard !urls.isEmpty else { return }
            if !verifying {
                if locked && (data["exitRest"] as? Bool ?? true) {
                    uncover(animated: true, openingExternal: true)
                }
                for url in urls {
                    NSWorkspace.shared.open(url)
                }
            }
        case "checkUpdates", "setAutomaticChecks", "openRelease":
            guard !verifying, !locked, message.webView?.url?.standardizedFileURL == entry.standardizedFileURL else { return }
            if command == "checkUpdates" { updates.check() }
            if command == "openRelease" { openRelease() }
            if command == "setAutomaticChecks", let enabled = data["enabled"] as? Bool { updates.setAutomatic(enabled) }
        case "setLoginItem":
            guard message.webView?.url?.standardizedFileURL == entry.standardizedFileURL,
                  let enabled = data["enabled"] as? Bool else { return }
            if verifying {
                precondition(previewStep == 20 && enabled)
                previewStep = 21
                player.evaluateJavaScript("updateLoginItem('on');byId('loginItem').checked") { [weak self] result, error in
                    precondition(result as? Bool == true && error == nil)
                    print("PASS: WKWebView login switch request and native confirmation, no system mutation")
                    self?.previewStep = 10
                    self?.player.evaluateJavaScript("prefs.reminders[0].due=Date.now()+350;notify()")
                }
                return
            }
            setLoginItem(enabled)
        case "reminder": showReminder(data)
        case "lock": cover(compact: data["compact"] as? Bool ?? false)
        case "windowMode" where locked:
            guard let requested = data["compact"] as? Bool, requested != compact else { return }
            compact = requested
            layoutCurtains(on: NSScreen.screens, switching: true)
        case "awaitInput" where locked && waitingSince == nil:
            waitingSince = ProcessInfo.processInfo.systemUptime
            display("休息结束")
            secondary.forEach { $0.setWaiting(true); $0.countdown.stringValue = secondaryStatus }
        case "waitingInspect" where locked:
            let open = data["open"] as? Bool ?? false
            waitingDetailOpen = open
            if !open && waitingSince != nil {
                waitingSince = ProcessInfo.processInfo.systemUptime
            }
        case "unlock":
            if locked {
                uncover(animated: data["animated"] as? Bool ?? true, openingExternal: data["openingExternal"] as? Bool ?? false)
            } else if exitingCurtains.isEmpty {
                player.evaluateJavaScript("if(typeof finalizeUnlock==='function')finalizeUnlock()")
            }
        case "scenery" where locked:
            guard let photos = data["photos"] as? [String] else { return }
            landscapes = photos
            if let rawCaptions = data["captions"] as? [[String: Any]] {
                landscapeCaptions = rawCaptions.map { item in
                    SceneryCaption(
                        title: item["title"] as? String ?? "",
                        region: item["region"] as? String ?? "",
                        intro: item["intro"] as? String ?? "",
                        topBright: (item["topTone"] as? String) == "bright",
                        trScrim: CGFloat(item["trScrim"] as? Double ?? 0.42),
                        blScrim: CGFloat(item["blScrim"] as? Double ?? 0.54)
                    )
                }
            } else {
                landscapeCaptions = []
            }
            for (index, (backdrop, path)) in zip(secondary, photos.dropFirst()).enumerated() {
                let cap = landscapeCaptions.indices.contains(index + 1) ? landscapeCaptions[index + 1] : nil
                backdrop.display(path, caption: cap)
            }
        case "tick" where locked && waitingSince == nil:
            lastPulse = Date()
            paused = data["paused"] as? Bool ?? false
            let left = data["left"] as? Int ?? 0
            let text = paused ? "已暂停" : String(format: "%02d:%02d", left/60, left%60)
            display(text)
            secondary.forEach { $0.countdown.stringValue = secondaryStatus }
        case "quit": quit()
        case "closePanel": hidePanel()
        default: break
        }
        if verifying { verify(command) }
    }

    private func verify(_ command: String) {
        switch (previewStep,command) {
        case (0,"schedule"):
            precondition(deadline > 0)
            verifyMenuButton()
            precondition(reminderAt > Date().timeIntervalSince1970 * 1000 + 2390000)
            verifyActivity()
            previewStep = 30
            player.evaluateJavaScript("deadline=Date.now()+378000; prefs.reminders[0].due=Date.now()+64000")
            setActivity(.meeting)
        case (30,"schedule"):
            precondition(pauseReason == .meeting && deadline == 0 && reminderAt == 0 && !locked)
            previewStep = 31
            setActivity(.idle)
        case (31,"schedule"):
            precondition(pauseReason == .idle && deadline == 0 && reminderAt == 0 && !locked)
            previewStep = 32
            setActivity(.none)
        case (32,"schedule"):
            let now = Date().timeIntervalSince1970 * 1000
            precondition(abs(deadline - now - 378000) < 1000 && abs(reminderAt - now - 64000) < 1000)
            print("PASS: native meeting to idle transition freezes both timers and resumes without reset")
            previewStep = 34
            player.evaluateJavaScript("prefs.minutes=60;deadline=Date.now()+600000;settings();byId('minutes').value=30;byId('snooze').value=60;applySettings()")
        case (34,"schedule"):
            precondition(nextFocus == 30 && noticeCard.primaryButton.title == "开始新专注" && noticeCard.skipButton.isHidden)
            precondition(noticeCard.snoozeMinutes == [1, 5, 60] && noticeCard.snoozeButtons[2].title == "+60 分")
            precondition(noticeCard.detailLabel.stringValue == "已达目标 · 下一轮 30 分钟")
            precondition(noticeCard.snoozeButtons.allSatisfy { $0.fittingSize.width <= $0.frame.width })
            previewStep = 35
            noticeCard.snoozeButtons[2].performClick(nil)
        case (35,"schedule"):
            precondition(!locked && nextFocus == 30 && abs(deadline - Date().timeIntervalSince1970 * 1000 - 3600000) < 1000)
            previewStep = 36
            player.evaluateJavaScript("deadline=Date.now()-1;tick(true)")
        case (36,"schedule"):
            precondition(!locked && nextFocus == 0 && abs(deadline - Date().timeIntervalSince1970 * 1000 - 1800000) < 1000)
            print("PASS: over-target notice, native decline action, 60-minute deferral and new focus without lock")
            previewStep = 37
            player.evaluateJavaScript("prefs.minutes=25;prefs.snooze=5;scheduleFocus(15000,interval()-15000);notify()")
        case (37,"schedule"):
            precondition(noticeCard.snoozeMinutes == [1, 5, 15] && noticeCard.primaryButton.title == "立即休息" && !noticeCard.skipButton.isHidden)
            precondition(noticeCard.countdownLabel.stringValue == "00:15" && noticeCard.detailLabel.stringValue.contains("即将休息"))
            func captureNotice(_ path: String, appearance: NSAppearance.Name) {
                noticeCard.appearance = NSAppearance(named: appearance)
                noticeCard.configure(seconds: 12, total: 15, lesson: noticeLesson, breakMinutes: noticeBreakMinutes, nextFocus: 0, snooze: 5, animated: false)
                noticeCard.updateColors()
                noticeCard.layoutSubtreeIfNeeded()
                let bitmap = noticeCard.bitmapImageRepForCachingDisplay(in: noticeCard.bounds)!
                noticeCard.cacheDisplay(in: noticeCard.bounds, to: bitmap)
                try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path), options: .withoutOverwriting)
            }
            if let path = ProcessInfo.processInfo.environment["INTERLUDE_NOTICE_DARK_PNG"] {
                captureNotice(path, appearance: .darkAqua)
            }
            if let path = ProcessInfo.processInfo.environment["INTERLUDE_NOTICE_LIGHT_PNG"] {
                captureNotice(path, appearance: .aqua)
            }
            noticeCard.appearance = nil
            noticeCard.updateColors()
            previewStep = 38
            noticeCard.snoozeButtons[0].performClick(nil)
        case (38,"schedule"):
            precondition(!locked && nextFocus == 0 && abs(deadline - Date().timeIntervalSince1970 * 1000 - 60000) < 1500)
            previewStep = 39
            player.evaluateJavaScript("scheduleFocus(14000,interval()-14000);notify()")
        case (39,"schedule"):
            precondition(!locked && noticeCard.countdownLabel.stringValue == "00:14")
            previewStep = 40
            noticeCard.snoozeButtons[1].performClick(nil)
        case (40,"schedule"):
            precondition(!locked && abs(deadline - Date().timeIntervalSince1970 * 1000 - 300000) < 1500)
            previewStep = 41
            player.evaluateJavaScript("scheduleFocus(15000,interval()-15000);notify()")
        case (41,"schedule"):
            previewStep = 42
            noticeCard.snoozeButtons[2].performClick(nil)
        case (42,"schedule"):
            precondition(!locked && abs(deadline - Date().timeIntervalSince1970 * 1000 - 900000) < 1500)
            previewStep = 43
            player.evaluateJavaScript("scheduleFocus(15000,interval()-15000);notify()")
        case (43,"schedule"):
            previewStep = 44
            noticeCard.skipButton.performClick(nil)
        case (44,"schedule"):
            precondition(!locked && abs(deadline - Date().timeIntervalSince1970 * 1000 - 1500000) < 1500)
            previewStep = 45
            player.evaluateJavaScript("scheduleFocus(15000,interval()-15000);notify()")
        case (45,"schedule"):
            previewStep = 46
            noticeCard.primaryButton.performClick(nil)
        case (46,"lock"):
            precondition(locked)
            print("PASS: liquid-glass pre-break notice (+1/+5/+15 deferral, re-notice, skip, immediate break)")
            previewStep = 47
            setActivity(.video)
        case (47,"schedule") where !locked:
            precondition(pauseReason == .video && !locked && deadline == 0)
            previewStep = 48
            setActivity(.camera)
        case (48,"schedule"):
            precondition(pauseReason == .camera && !locked && deadline == 0)
            previewStep = 49
            setActivity(.none)
        case (49,"schedule"):
            precondition(pauseReason == .none && deadline > Date().timeIntervalSince1970 * 1000 + 15500)
            print("PASS: native camera/video pause auto-skips active break and restores with buffer")
            previewStep = 33
            player.evaluateJavaScript("scheduleFocus();notify()")
        case (33,"schedule"):
            previewStep = 20
            let sample: [String: Any] = ["installed": version, "automatic": true, "available": "1.0.0",
                                         "checkedAt": 1000, "outcome": "available", "checking": false]
            player.callAsyncJavaScript("""
            const before=deadline
            setUpdateState(info)
            byId('updateBadge').click()
            const displayed=modal.open && byId('automaticChecks').checked && !byId('openRelease').hidden
            modal.close()
            setUpdateState({...info,available:'',outcome:'current'})
            return displayed && !byId('updateBadge') && before===deadline
            """, arguments: ["info": sample], in: nil, in: .page) { [weak self] result in
                guard case .success(let value) = result, value as? Bool == true else { fatalError("Update panel verification failed") }
                print("PASS: native update badge, panel and check state without a live request or focus reset")
                self?.player.evaluateJavaScript("updateLoginItem('off');byId('loginItem').click()")
            }
        case (10,"reminder"):
            precondition(!locked && !reminder.isVisible && reminderExpiry > Date())
            precondition(reminderTitle.stringValue == "喝口水吧" && reminderDetail.stringValue.contains("40 分钟"))
            precondition(reminderPulse.kind == .water)
            precondition(deadline > Date().timeIntervalSince1970 * 1000 + 1490000)
            precondition(soundSynth.isPlaying && soundSynth.duration >= 0.8)
            precondition(reminderTitle.frame.minY > reminderDetail.frame.maxY)
            precondition(reminderPill.frame.maxX < reminderDismiss.frame.minX)
            func capture(_ path: String, at seconds: Double) {
                reminderPulse.setElapsed(seconds)
                let view = reminder.contentView!
                view.layoutSubtreeIfNeeded()
                let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path), options: .withoutOverwriting)
            }
            if let path = ProcessInfo.processInfo.environment["INTERLUDE_REMINDER_PNG"] { capture(path, at: 1.05) }
            if let folder = ProcessInfo.processInfo.environment["INTERLUDE_REMINDER_FRAMES"] {
                for frame in 0..<Int(ReminderPulse.period * 30) {
                    autoreleasepool { capture("\(folder)/\(frame).png", at: Double(frame) / 30) }
                }
            }
            if let dir = ProcessInfo.processInfo.environment["INTERLUDE_VERIFY_DIR"] {
                reminderHost.appearance = NSAppearance(named: .darkAqua)
                updateReminderInk()
                for (tag, sec) in [("water-01-hollow", 0.15), ("water-02-rise", 0.85), ("water-03-slosh", 1.35), ("water-04-calm", 2.45)] {
                    capture("\(dir)/native-\(tag).png", at: sec)
                }
                showReminder(["text": "站一下", "minutes": 45, "preview": true, "volume": 0])
                precondition(reminderPulse.kind == .stand)
                for (tag, sec) in [("stand-01-crouch", 0.15), ("stand-02-upright", 0.88), ("stand-03-stretch", 1.58), ("stand-04-settle", 2.50)] {
                    capture("\(dir)/native-\(tag).png", at: sec)
                }
                showReminder(["text": "放松眼睛", "minutes": 20, "preview": true, "volume": 0])
                precondition(reminderPulse.kind == .eye)
                capture("\(dir)/native-eye-blink.png", at: 0.68)
                reminderHost.appearance = NSAppearance(named: .aqua)
                updateReminderInk()
                showReminder(["text": "喝口水吧", "minutes": 40, "preview": true, "volume": 0])
                capture("\(dir)/native-water-light.png", at: 0.95)
                reminderHost.appearance = nil
                updateReminderInk()
            }
            let singleLine = reminderTitle.frame.height
            showReminder(["text": String(repeating: "喝水", count: 12), "minutes": 720, "preview": true, "volume": 0])
            precondition(!soundSynth.isPlaying && reminderExpiry.timeIntervalSinceNow <= 4)
            precondition(reminderTitle.frame.height > singleLine && reminderTitle.frame.minY > reminderDetail.frame.maxY)
            precondition(reminderTitle.frame.maxY <= reminderPill.frame.height && reminderTitle.frame.maxX <= reminderPill.frame.width)
            precondition(reminderPill.frame.maxX < reminderDismiss.frame.minX)
            if let path = ProcessInfo.processInfo.environment["INTERLUDE_LONG_REMINDER_PNG"] { capture(path, at: 1.1) }
            dismissReminder()
            print("PASS: reminder chime playback at test volume zero, silent preview and V8 glass glyph layout")
            print("PASS: native timer delivered 40-minute reminder offscreen without resetting focus, 24-character layout")
            if let dir = ProcessInfo.processInfo.environment["INTERLUDE_VERIFY_DIR"] {
                Task { @MainActor in
                    _ = try? await player.evaluateJavaScript("reminders();document.querySelector('[data-qtext=\"站一下\"]')?.click();document.querySelector('[data-qtext=\"放松眼睛\"]')?.click();document.getAnimations({subtree:true}).forEach(a=>a.finish());true")
                    try? await Task.sleep(nanoseconds: 220_000_000)
                    if let img = try? await player.takeSnapshot(configuration: nil),
                       let tiff = img.tiffRepresentation,
                       let rep = NSBitmapImageRep(data: tiff),
                       let png = rep.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: "\(dir)/app-settings-reminders.png"))
                    }
                    _ = try? await player.evaluateJavaScript("modal.close();true")
                    previewStep = 1
                    _ = try? await player.evaluateJavaScript("prefs.sound=false;deadline=Date.now()-1;notify()")
                }
            } else {
                previewStep = 1
                player.evaluateJavaScript("prefs.sound=false;deadline=Date.now()-1;notify()")
            }
        case (1,"lock"):
            precondition(locked && !curtains.isEmpty && curtains.count == NSScreen.screens.count)
            precondition(landscapes.isEmpty && secondary.allSatisfy { !$0.hasPhoto })
            precondition(curtains.allSatisfy { window in NSScreen.screens.contains { $0.frame == window.frame } && !window.isVisible })
            print("Offscreen curtains: \(curtains.count), sizes: \(curtains.map { $0.frame.size })")
            let original = curtains
            let originalFrame = original[0].frame
            for iteration in 1...50 {
                if iteration == 25 {
                    original[0].setFrame(originalFrame.insetBy(dx: 25, dy: 25), display: false)
                }
                NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
                guard curtains.elementsEqual(original, by: { $0 === $1 }), player.window === original[0],
                      original[0].frame == originalFrame, player.frame.size == originalFrame.size else {
                    print("FAIL: screen notification \(iteration) replaced the training window or lost layout")
                    exit(1)
                }
            }
            print("PASS: 50 screen notifications, stable training window and in-place resizing")
            let displays = NSScreen.screens
            if displays.count > 1, let initial = displays.first(where: { $0.displayID == trainingDisplay }) {
                for layout in [Array(displays.reversed()), [initial], displays, displays.filter { $0 !== initial }, displays] {
                    let retained = layout.first { $0.displayID == trainingDisplay }
                    layoutCurtains(on: layout)
                    guard curtains.count == layout.count, secondary.count == layout.count - 1,
                          curtains.first === original[0], player.window === original[0],
                          player.frame.size == original[0].frame.size,
                          retained == nil || original[0].frame == retained?.frame,
                          layout.allSatisfy({ monitor in curtains.contains { $0.frame == monitor.frame && !$0.isVisible } }) else {
                        print("FAIL: display reconfiguration changed the player window or lost coverage")
                        exit(1)
                    }
                }
                print("PASS: simulated screen reorder, disconnect, reconnect and training display removal")
            }
            previewStep = 2
            player.evaluateJavaScript("""
            (()=>{
              const check=(kind,time)=>{
                if(session.kind!==kind) start(kind,true)
                session.start=performance.now()-time*1000
                render()
                const rect=byId('scene').getBoundingClientRect()
                if(rect.width<1 || rect.bottom>innerHeight) throw Error(kind)
              }
              check('eye',5)
              if(byId('breath').textContent!=='轻轻吸气') throw Error('eye')
              check('foot',22.82)
              if(byId('hit0').style.opacity!=='1' || byId('hit1').style.opacity!=='0') throw Error('foot')
              pause();pause()
              check('lift',29)
              if(!byId('move').textContent.includes('小休')) throw Error('lift')
              check('shrug',6)
              if(!byId('sleeve').getAttribute('d') || !byId('move').textContent.includes('保持')) throw Error('shrug')
              check('spread',11)
              if(!byId('finger4').style.transform || !byId('move').textContent.includes('并拢')) throw Error('spread')
              check('spread',31)
              if(session.scene!=='rest' || session.limit>=300 || !byId('restClock') || today().length!==1) throw Error('rest')
              session.start=performance.now()-(session.limit-10)*1000
              render()
              if(byId('restClock').textContent!=='00:10') throw Error('countdown')
              return true
            })()
            """) { [weak self] result, error in
                precondition(result as? Bool == true, "WKWebView verification failed: \(String(describing: error))")
                guard let self else { return }
                precondition(self.locked && self.curtains.count == NSScreen.screens.count && self.lastText == "00:10")
                precondition(self.secondary.allSatisfy { $0.countdown.stringValue.contains("00:10") })
                print("PASS: native lessons, shared break budget, free rest with synchronized displays")
            }
        case (2,"scenery"):
            previewStep = 20
            Task {
                await verifyLandscapes()
                let plaqueOk = try? await player.evaluateJavaScript("!!byId('sceneryTitle')?.textContent && !byId('sceneryPlaque')?.hidden") as? Bool
                precondition(plaqueOk == true, "Missing wallpaper plaque during free rest")
                if let dir = ProcessInfo.processInfo.environment["INTERLUDE_VERIFY_DIR"] {
                    @MainActor func saveWeb(_ name: String) async {
                        _ = try? await player.evaluateJavaScript("document.getAnimations({subtree:true}).forEach(a=>a.finish());true")
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        let cfg = WKSnapshotConfiguration()
                        cfg.afterScreenUpdates = true
                        if let img = try? await player.takeSnapshot(configuration: cfg),
                           let tiff = img.tiffRepresentation,
                           let rep = NSBitmapImageRep(data: tiff),
                           let png = rep.representation(using: .png, properties: [:]) {
                            try? png.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
                        }
                    }
                    await saveWeb("app-rest-default")
                    for (tag, photo) in [("app-rest-verified-braies", "scenery/afternoon-01.webp"),
                                         ("app-rest-bright-kythira", "scenery/afternoon-08.webp"),
                                         ("app-rest-unverified-scene", "scenery/morning-01.webp")] {
                        _ = try? await player.evaluateJavaScript("""
                        new Promise(res => {
                          const orig = nextLandscape;
                          nextLandscape = () => '\(photo)';
                          changeLandscape();
                          nextLandscape = orig;
                          const check = () => {
                            const imgs = [...app.querySelectorAll('img.landscape')];
                            const cur = imgs.find(i => i.getAttribute('src') === '\(photo)');
                            if (byId('sceneryPlaque')?.dataset.photo === '\(photo)' && cur?.complete && cur.naturalWidth > 0) {
                              cur.style.animation = 'none';
                              cur.style.opacity = '1';
                              document.getAnimations({subtree:true}).forEach(a => a.finish());
                              imgs.forEach(i => { if (i !== cur) i.remove(); });
                              requestAnimationFrame(() => requestAnimationFrame(() => res(true)));
                            } else setTimeout(check, 40);
                          };
                          setTimeout(check, 60);
                        })
                        """)
                        await saveWeb(tag)
                    }
                    // Also render an offscreen secondary RestBackdrop bitmap with verified caption
                    let sampleBackdrop = RestBackdrop(frame: NSRect(x: 0, y: 0, width: 1280, height: 720))
                    sampleBackdrop.countdown.stringValue = "04:12"
                    sampleBackdrop.display("scenery/afternoon-01.webp", caption: SceneryCaption(
                        title: "布莱埃斯湖", region: "意大利南蒂罗尔",
                        intro: "多洛米蒂山谷深处的冰川高山湖，碧蓝湖水映着石灰岩峭壁与木船。",
                        topBright: false, trScrim: 0.34, blScrim: 0.50
                    ))
                    await sampleBackdrop.loading?.value
                    sampleBackdrop.layoutSubtreeIfNeeded()
                    if let bmp = sampleBackdrop.bitmapImageRepForCachingDisplay(in: sampleBackdrop.bounds) {
                        sampleBackdrop.cacheDisplay(in: sampleBackdrop.bounds, to: bmp)
                        try? bmp.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/native-secondary-backdrop.png"))
                    }
                }
                let displays = NSScreen.screens
                if displays.count > 1, let primary = displays.first(where: { $0.displayID == trainingDisplay }) {
                    layoutCurtains(on: [primary])
                    precondition(secondary.isEmpty && !landscapes.isEmpty)
                    layoutCurtains(on: displays)
                    precondition(secondary.count == displays.count - 1)
                    await verifyLandscapes()
                    print("PASS: restore secondary wallpapers after disconnect and reconnect during free rest")
                }
                _ = try await player.evaluateJavaScript("pause();act('windowMode')")
            }
        case (20,"windowMode"):
            precondition(compact && locked && paused && curtains.count == 1 && secondary.isEmpty)
            guard let monitor = NSScreen.screens.first(where: { $0.displayID == trainingDisplay }), let window = curtains.first else { fatalError("Missing training display") }
            precondition(window.frame == trainingFrame(on: monitor) && window.frame.maxX == monitor.visibleFrame.maxX - 16 && window.frame.minY == monitor.visibleFrame.minY + 16)
            precondition(player.window === window && player.frame.size == window.frame.size)
            setActivity(.sleep)
            guard locked && compact && paused && player.window === window else {
                print("FAIL: sleep dismissed the paused corner break")
                exit(1)
            }
            setActivity(.none)
            precondition(locked && compact && paused && player.window === window)
            layoutCurtains(on: [monitor])
            precondition(curtains.first === window && secondary.isEmpty)
            if let dir = ProcessInfo.processInfo.environment["INTERLUDE_VERIFY_DIR"] {
                Task { @MainActor in
                    _ = try? await player.evaluateJavaScript("act('resume');document.getAnimations({subtree:true}).forEach(a=>a.finish());true")
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    if let img = try? await player.takeSnapshot(configuration: nil),
                       let tiff = img.tiffRepresentation,
                       let rep = NSBitmapImageRep(data: tiff),
                       let png = rep.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: "\(dir)/app-rest-compact-320x352.png"))
                    }
                    _ = try? await player.evaluateJavaScript("act('pause');true")
                    try? await Task.sleep(nanoseconds: 80_000_000)
                    previewStep = 21
                    _ = try? await player.evaluateJavaScript("act('windowMode')")
                }
            } else {
                previewStep = 21
                player.evaluateJavaScript("act('windowMode')")
            }
        case (21,"windowMode"):
            precondition(!compact && locked && paused && curtains.count == NSScreen.screens.count)
            precondition(secondary.count == curtains.count - 1 && player.window === curtains.first)
            precondition(secondary.allSatisfy { $0.countdown.stringValue.contains("已暂停") })
            print("PASS: corner placement, secondary screen removal and fullscreen restore while paused")
            Task {
                await verifyLandscapes()
                previewStep = 2
                _ = try await player.evaluateJavaScript("pause();session.start-=10010;render()")
            }
        case (2,"awaitInput"):
            guard let since = waitingSince else { fatalError("Missing rest input baseline") }
            lastPulse = Date(timeIntervalSinceNow: -60)
            update()
            checkRestInput(at: since + 60, inactive: 61)
            precondition(locked && !paused && deadline == 0 && lastText == "休息结束")
            precondition(curtains.count == NSScreen.screens.count && secondary.allSatisfy { $0.hasPhoto && $0.countdown.stringValue.contains("按任意键") })
            let photos = landscapes
            let original = curtains
            for name in [Self.screenLock, NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification,
                         NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
                powerChanged(Notification(name: name))
                checkRestInput(at: since + 60, inactive: 0)
                precondition(sleeping && pauseReason == .sleep && locked && landscapes == photos)
            }
            powerChanged(Notification(name: Notification.Name("com.apple.screenIsUnlocked")))
            precondition(!sleeping)
            setActivity(.none)
            let wake = ProcessInfo.processInfo.systemUptime
            checkRestInput(at: wake + 0.25, inactive: 0)
            checkRestInput(at: wake + 3, inactive: 2.8)
            precondition(locked && waitingSince != nil && lastPulse.timeIntervalSinceNow > -8)
            precondition(curtains.elementsEqual(original, by: { $0 === $1 }) && landscapes == photos)
            print("PASS: lock, display sleep and system sleep preserve wallpapers until a fresh post-unlock input")
            previewStep = 24
            checkRestInput(at: wake + 3, inactive: 0.1)
            print("PASS: wallpapers survive watchdog and pre-expiry input; new system input releases all screens")
        case (24,"schedule") where !locked:
            precondition(curtains.isEmpty && landscapes.isEmpty && waitingSince == nil && player.window === main && deadline > 0)
            print("PASS: scheduled lock, layout, completion, restore, restart")
            previewStep = 22
            player.evaluateJavaScript("prefs.compact=true;start('foot')")
        case (22,"lock"):
            precondition(compact && locked && curtains.count == 1 && secondary.isEmpty && !curtains[0].isVisible)
            previewStep = 23
            player.evaluateJavaScript("finish('skip')")
        case (23,"schedule") where !locked:
            precondition(!compact && curtains.isEmpty && player.window === main && player.frame.size == panel.bounds.size)
            print("PASS: start directly in corner and return to panel")
            verifyAppleExitTransitions()
            exit(0)
        default: break
        }
    }

    private func verifyAppleExitTransitions() {
        // 1. Animated full-screen exit: Frame 0 unlocked + click-through + exitingCurtains active + no home() flash
        verifyAnimateExit = true
        verifyReducedMotionOverride = false
        cover(compact: false)
        precondition(locked && !curtains.isEmpty && player.window === curtains.first && player.acceptsFirstMouse(for: nil))
        uncover(animated: true)
        precondition(!locked && curtains.isEmpty && !exitingCurtains.isEmpty)
        precondition(exitingCurtains.allSatisfy { $0.ignoresMouseEvents })
        precondition(abs(lastExitDuration - 0.44) < 0.001)
        // Interrupt mid-flight via cover() -> zero leftover exitingCurtains, player seamlessly re-hosted
        cover(compact: false)
        precondition(locked && exitingCurtains.isEmpty && curtains.count == NSScreen.screens.count && player.window === curtains.first && player.acceptsFirstMouse(for: nil))

        // 2. Animated compact exit (0.28s) + interrupt mid-flight via finishPendingUncover / showMain path
        uncover(animated: false)
        cover(compact: true)
        precondition(locked && compact && curtains.count == 1 && player.acceptsFirstMouse(for: nil))
        uncover(animated: true)
        precondition(!locked && !exitingCurtains.isEmpty && exitingCurtains[0].ignoresMouseEvents)
        precondition(abs(lastExitDuration - 0.28) < 0.001)
        finishPendingUncover(restoreMainIfNeeded: false)
        precondition(exitingCurtains.isEmpty && player.superview === panel && player.frame.size == panel.bounds.size)

        // 3. Reduced motion branch -> 0.20s pure cross-fade (no 0ms hard cut!)
        verifyReducedMotionOverride = true
        cover(compact: false)
        uncover(animated: true)
        precondition(!locked && !exitingCurtains.isEmpty && abs(lastExitDuration - 0.20) < 0.001)
        finishPendingUncover(restoreMainIfNeeded: false)
        precondition(exitingCurtains.isEmpty && player.superview === panel)

        verifyAnimateExit = false
        verifyReducedMotionOverride = nil
        print("PASS: Apple Design enter/exit transitions (0ms click-through, 0.44s full / 0.28s compact / 0.20s reduced-motion, mid-flight interruptibility)")
    }

    private func verifyLandscapes() async {
        precondition(landscapes.count >= curtains.count && Set(landscapes).count == landscapes.count)
        for (index, backdrop) in secondary.enumerated() {
            await backdrop.loading?.value
            precondition(backdrop.source == landscapes[index + 1] && backdrop.hasPhoto)
            precondition(backdrop.bounds.size == curtains[index + 1].frame.size)
        }
        print("PASS: distinct rest wallpapers across \(curtains.count) screens: \(landscapes.prefix(curtains.count))")
    }

    private func verifyActivity() {
        precondition(detectMeetings && idleMinutes == 5 && PauseReason.inactiveSeconds >= 0)
        precondition(PauseReason.current(meeting: false, idleMinutes: 5, inactiveSeconds: 299.9, training: false) == .none)
        precondition(PauseReason.current(meeting: false, idleMinutes: 5, inactiveSeconds: 300, training: false) == .idle)
        precondition(PauseReason.current(meeting: false, idleMinutes: 0, inactiveSeconds: 900, training: false) == .none)
        precondition(PauseReason.current(meeting: false, idleMinutes: 1, inactiveSeconds: 900, training: true) == .none)
        precondition(PauseReason.current(meeting: true, idleMinutes: 5, inactiveSeconds: 900, training: true) == .meeting)
        let browser = MeetingAudio(bundleID: "com.google.Chrome.helper", input: false, output: true)!
        let messenger = MeetingAudio(bundleID: "com.electron.lark.helper", input: false, output: true)!
        precondition(MeetingAudio(bundleID: "com.tencent.meeting", input: false, output: false) == nil)
        precondition(MeetingAudio(bundleID: "com.apple.VoiceMemos", input: true, output: false) == nil)
        var calls = MeetingState()
        func sample(_ audio: [MeetingAudio], at time: Double) -> Bool {
            calls.sample(audio, desktop: DesktopMeetings.observe([:], audio: audio), now: time)
        }
        precondition(!sample([browser, messenger], at: 0))
        precondition(sample([MeetingAudio(bundleID: "com.electron.lark", input: true, output: true)!], at: 2))
        precondition(sample([messenger], at: 7) && sample([messenger], at: 12))
        precondition(sample([], at: 16) && !sample([browser], at: 21))
        precondition(sample([MeetingAudio(bundleID: "us.zoom.xos", input: false, output: true)!], at: 25))
        precondition(!sample([], at: 35))
        if meetingMonitor.supported {
            _ = DesktopMeetings.observe(DesktopMeetings.runningClients(), audio: MeetingAudio.activeClients())
        }
        print("PASS: idle thresholds, training protection, microphone to mute, CoreAudio supported=\(meetingMonitor.supported)")
        verifyMutedMeetings()
        verifyMediaAndVideo()
    }

    private func verifyMediaAndVideo() {
        precondition(detectCamera && detectVideo)
        precondition(PauseReason.current(meeting: true, camera: true, video: true, idleMinutes: 5, inactiveSeconds: 900, training: false) == .meeting)
        precondition(PauseReason.current(meeting: false, camera: true, video: true, idleMinutes: 5, inactiveSeconds: 900, training: false) == .camera)
        precondition(PauseReason.current(meeting: false, camera: false, video: true, idleMinutes: 5, inactiveSeconds: 900, training: false) == .video)
        precondition(PauseReason.current(meeting: false, camera: false, video: true, idleMinutes: 5, inactiveSeconds: 900, training: true) == .video)

        // 1. Real zero-permission CoreMediaIO camera probe + real host VideoPlaybackDetector scan
        let liveCamera = CameraInputDetector.isCameraActive()
        let liveApps = VideoPlaybackDetector.runningAppInfos()
        let liveSnapshot = VideoPlaybackDetector.captureSnapshot(runningApps: liveApps)
        let liveEval = VideoPlaybackDetector.evaluate(snapshot: liveSnapshot)
        // Explicitly filter live host snapshot to ONLY Mira / WeType assertions -> MUST NEVER trigger video!
        let hostMiraWeTypeAssertions = liveSnapshot.displayAssertions.filter { a in
            let p = liveSnapshot.processes[a.pid]
            let b = (p?.bundleID ?? "").lowercased()
            let e = (p?.executablePath ?? "").lowercased()
            let n = a.name.lowercased()
            return b.contains("mira") || e.contains("mira") || b.contains("wetype") || e.contains("wetype") || n.contains("wetype") || n == "electron"
        }
        let miraWeTypeOnly = VideoEvidenceSnapshot(
            processes: liveSnapshot.processes,
            displayAssertions: hostMiraWeTypeAssertions,
            audioOutputPIDs: [],
            visibleWindowPIDs: liveSnapshot.visibleWindowPIDs
        )
        precondition(!VideoPlaybackDetector.evaluate(snapshot: miraWeTypeOnly).active)

        // 2. Synthetic anti-false-positive verification (Mira, WeType, pure music, caffeinate, NLE, minimized browser)
        let miraProc = VideoProcessInfo(pid: 1056, parentPID: 1, bundleID: "com.mira.desktop", executablePath: "/Applications/Mira.app/Contents/MacOS/Mira")
        let weTypeProc = VideoProcessInfo(pid: 2048, parentPID: 1, bundleID: "com.tencent.inputmethod.wetype", executablePath: "/Library/Input Methods/WeType.app/Contents/MacOS/WeType")
        let spotifyProc = VideoProcessInfo(pid: 3001, parentPID: 1, bundleID: "com.spotify.client", executablePath: "/Applications/Spotify.app/Contents/MacOS/Spotify")
        let musicProc = VideoProcessInfo(pid: 3002, parentPID: 1, bundleID: "com.apple.Music", executablePath: "/System/Applications/Music.app/Contents/MacOS/Music")
        let caffProc = VideoProcessInfo(pid: 3003, parentPID: 1, bundleID: "", executablePath: "/usr/bin/caffeinate")
        let fcpProc = VideoProcessInfo(pid: 3004, parentPID: 1, bundleID: "com.apple.FinalCut", executablePath: "/Applications/Final Cut Pro.app/Contents/MacOS/Final Cut Pro")
        let negSnap = VideoEvidenceSnapshot(
            processes: [1056: miraProc, 2048: weTypeProc, 3001: spotifyProc, 3002: musicProc, 3003: caffProc, 3004: fcpProc],
            displayAssertions: [
                PowerAssertion(pid: 1056, name: "Electron"),
                PowerAssertion(pid: 2048, name: "WeType Voice Input Recording"),
                PowerAssertion(pid: 3001, name: "Spotify Playback"),
                PowerAssertion(pid: 3003, name: "caffeinate"),
                PowerAssertion(pid: 3004, name: "Final Cut Rendering")
            ],
            audioOutputPIDs: [3001, 3002],
            visibleWindowPIDs: [1056, 2048, 3001, 3002, 3004]
        )
        precondition(!VideoPlaybackDetector.evaluate(snapshot: negSnap).active)

        // 3. Synthetic positive verification (IINA muted, VLC audio+window, Ego Lite Video Wake Lock, Safari WebKit.GPU)
        let iinaProc = VideoProcessInfo(pid: 4001, parentPID: 1, bundleID: "com.colliderli.iina", executablePath: "/Applications/IINA.app/Contents/MacOS/IINA")
        let iinaMuted = VideoEvidenceSnapshot(processes: [4001: iinaProc], displayAssertions: [PowerAssertion(pid: 4001, name: "IINA video playback")], audioOutputPIDs: [], visibleWindowPIDs: [4001])
        precondition(VideoPlaybackDetector.evaluate(snapshot: iinaMuted).matchedFamily == "player:iina")

        let egoMain = VideoProcessInfo(pid: 5001, parentPID: 1, bundleID: "com.citrolabs.ego.lite", executablePath: "/Applications/ego lite.app/Contents/MacOS/ego lite")
        let egoHelper = VideoProcessInfo(pid: 5002, parentPID: 5001, bundleID: "com.citrolabs.ego.lite.helper", executablePath: "/Applications/ego lite.app/Contents/Frameworks/Helper")
        let egoPlaying = VideoEvidenceSnapshot(processes: [5001: egoMain, 5002: egoHelper], displayAssertions: [PowerAssertion(pid: 5002, name: "Video Wake Lock")], audioOutputPIDs: [], visibleWindowPIDs: [5001])
        precondition(VideoPlaybackDetector.evaluate(snapshot: egoPlaying).matchedFamily == "browser:ego")
        let egoMinimized = VideoEvidenceSnapshot(processes: [5001: egoMain, 5002: egoHelper], displayAssertions: [PowerAssertion(pid: 5002, name: "Video Wake Lock")], audioOutputPIDs: [5002], visibleWindowPIDs: [])
        precondition(!VideoPlaybackDetector.evaluate(snapshot: egoMinimized).active)

        let safariMain = VideoProcessInfo(pid: 6001, parentPID: 1, bundleID: "com.apple.Safari", executablePath: "/Applications/Safari.app/Contents/MacOS/Safari")
        let webkitGPU = VideoProcessInfo(pid: 6002, parentPID: 1, bundleID: "com.apple.WebKit.GPU", executablePath: "/System/Volumes/Preboot/Cryptexes/OS/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.GPU.xpc")
        let safariVideo = VideoEvidenceSnapshot(processes: [6001: safariMain, 6002: webkitGPU], displayAssertions: [PowerAssertion(pid: 6002, name: "Playing video")], audioOutputPIDs: [6002], visibleWindowPIDs: [6001])
        precondition(VideoPlaybackDetector.evaluate(snapshot: safariVideo).matchedFamily == "browser:safari")

        // 4. Debounce state machine (3s enter, 4s exit)
        var deb = MediaDebounceState(enterDelay: 3.0, exitDelay: 4.0)
        precondition(!deb.sample(true, now: 0) && !deb.sample(true, now: 2.0) && deb.sample(true, now: 3.0))
        precondition(deb.sample(false, now: 6.0) && !deb.sample(false, now: 7.0))

        // 5. Snooze tiers smart deduplication
        precondition(NoticeCardHostView.snoozeTiers(for: 5) == [1, 5, 15])
        precondition(NoticeCardHostView.snoozeTiers(for: 3) == [1, 3, 15])
        precondition(NoticeCardHostView.snoozeTiers(for: 10) == [1, 10, 15])
        precondition(NoticeCardHostView.snoozeTiers(for: 60) == [1, 5, 60])
        precondition(MeetingAudio.clientName("com.citrolabs.ego.lite.helper") == "com.citrolabs.ego.lite")
        precondition(MeetingAudio.clientName("com.alibaba.dingtalkmac") == "com.alibaba.dingtalkmac")

        print("PASS: zero-permission camera/video probes (liveCamera=\(liveCamera), liveVideo=\(liveEval.active), hostMiraWeTypeAssertions=\(hostMiraWeTypeAssertions.count) rejected, synthetic & debounce verified)")
        verifyP0P1Native(liveSnapshot: liveSnapshot, miraWeTypeOnly: miraWeTypeOnly)
    }

    private func verifyP0P1Native(liveSnapshot: VideoEvidenceSnapshot, miraWeTypeOnly: VideoEvidenceSnapshot) {
        // #2 Stealth: all 3 floating popups MUST default to sharingType == .none (cursor-following pill removed per user request)
        precondition(hideInScreenCapture && detectScreenRecording && flowProtect && globalHotkeysEnabled)
        precondition(toast.sharingType == .none && reminder.sharingType == .none && returnToast.panel.sharingType == .none)

        // #2 Screen recording detector: live host Mira/WeType rejected; OBS/CleanShot idle vs active; QuickTime record vs playback
        precondition(!ScreenRecordingDetector.evaluate(snapshot: miraWeTypeOnly).active)
        let obsProc = VideoProcessInfo(pid: 7001, parentPID: 1, bundleID: "com.obsproject.obs-studio", executablePath: "/Applications/OBS.app/Contents/MacOS/OBS")
        let cleanProc = VideoProcessInfo(pid: 7002, parentPID: 1, bundleID: "pl.maketheweb.cleanshotx", executablePath: "/Applications/CleanShot X.app/Contents/MacOS/CleanShot X")
        let qtProc = VideoProcessInfo(pid: 7003, parentPID: 1, bundleID: "com.apple.QuickTimePlayerX", executablePath: "/System/Applications/QuickTime Player.app/Contents/MacOS/QuickTime Player")
        let idleRecorders = VideoEvidenceSnapshot(processes: [7001: obsProc, 7002: cleanProc, 7003: qtProc], displayAssertions: [], audioOutputPIDs: [], audioInputPIDs: [], visibleWindowPIDs: [7001, 7002, 7003])
        precondition(!ScreenRecordingDetector.evaluate(snapshot: idleRecorders).active)
        let qtPlay = VideoEvidenceSnapshot(processes: [7003: qtProc], displayAssertions: [PowerAssertion(pid: 7003, name: "Playing movie")], audioOutputPIDs: [7003], audioInputPIDs: [], visibleWindowPIDs: [7003])
        precondition(!ScreenRecordingDetector.evaluate(snapshot: qtPlay).active)
        let qtRec = VideoEvidenceSnapshot(processes: [7003: qtProc], displayAssertions: [PowerAssertion(pid: 7003, name: "QuickTime Screen Recording")], audioOutputPIDs: [], audioInputPIDs: [], visibleWindowPIDs: [7003])
        precondition(ScreenRecordingDetector.evaluate(snapshot: qtRec).matchedFamily == "rec:quicktime")
        let obsRec = VideoEvidenceSnapshot(processes: [7001: obsProc], displayAssertions: [PowerAssertion(pid: 7001, name: "OBS Studio")], audioOutputPIDs: [], audioInputPIDs: [], visibleWindowPIDs: [7001])
        precondition(ScreenRecordingDetector.evaluate(snapshot: obsRec).matchedFamily == "rec:obs")
        precondition(PauseReason.current(recording: true, meeting: true, camera: true, video: true, idleMinutes: 5, inactiveSeconds: 900, training: true) == .recording)

        // #1 Flow Protection: typing & drag defer, 1.8s quiet releases, 90s max cap releases
        var flow = FlowProtectionState()
        precondition(flow.shouldDefer(flow: FlowSnapshot(typingAge: 0.4, dragAge: 10, mouseButtonsDown: false), now: 100))
        precondition(flow.shouldDefer(flow: FlowSnapshot(typingAge: 1.2, dragAge: 10, mouseButtonsDown: false), now: 101))
        precondition(!flow.shouldDefer(flow: FlowSnapshot(typingAge: 2.0, dragAge: 10, mouseButtonsDown: false), now: 102))
        precondition(flow.shouldDefer(flow: FlowSnapshot(typingAge: 10, dragAge: 0.3, mouseButtonsDown: true), now: 200))
        precondition(!flow.shouldDefer(flow: FlowSnapshot(typingAge: 10, dragAge: 0.1, mouseButtonsDown: true), now: 291))

        // Popup confirm-commit feedback states & centered transform verification
        let sampleBounds = NSRect(x: 0, y: 0, width: 100, height: 40)
        let tScale = GlassMotion.centeredTransform(bounds: sampleBounds, scale: 0.96)
        precondition(abs(tScale.m11 - 0.96) < 0.001 && abs(tScale.m41 - 2.0) < 0.001 && abs(tScale.m42 - 0.8) < 0.001)
        noticeCard.resetCommitState()
        noticeCard.applyCommitFeedback(.snooze(5), animated: false)
        precondition(noticeCard.dial.confirmed && noticeCard.snoozeButtons[1].committed && noticeCard.countdownLabel.stringValue == "已推迟 5 分钟")
        noticeCard.resetCommitState()
        precondition(!noticeCard.dial.confirmed && !noticeCard.snoozeButtons[1].committed)
        reminderDismiss.resetState()
        reminderDismiss.triggerConfirmFeedback()
        precondition(reminderDismiss.isConfirmed)
        reminderDismiss.resetState()
        precondition(!reminderDismiss.isConfirmed)

        // Verify wallpaper external jump allowlist (accepts wiki/maps/commons/unsplash https, rejects unsafe schemes/hosts)
        precondition(Self.allowedExternalURL("https://zh.wikipedia.org/wiki/%E5%AF%8C%E5%A3%AB%E5%B1%B1") != nil)
        precondition(Self.allowedExternalURL("https://maps.apple.com/?ll=35.3606,138.7274&q=%E5%AF%8C%E5%A3%AB%E5%B1%B1") != nil)
        precondition(Self.allowedExternalURL("https://commons.wikimedia.org/wiki/File:Test.jpg") != nil)
        precondition(Self.allowedExternalURL("https://unsplash.com/photos/X0OoHrPvgXE") != nil)
        precondition(Self.allowedExternalURL("file:///etc/passwd") == nil)
        precondition(Self.allowedExternalURL("javascript:alert(1)") == nil)
        precondition(Self.allowedExternalURL("https://evil.example.com/phish") == nil)

        // #7 Carbon global hotkeys register + unregister cleanly without crash/permission prompt
        let registered = hotkeys.registerAll()
        precondition(registered >= 0)
        hotkeys.unregisterAll()
        precondition(hotkeys.registeredCount == 0)

        // #7 Menu icon 4 states + right-click menu structure
        for state in MenuIconState.allCases {
            let img = MenuIconRenderer.icon(for: state)
            precondition(img.isTemplate && img.isValid)
        }
        let normalMenu = buildStatusMenu()
        precondition(normalMenu.items.contains { $0.title == "推迟休息" && $0.submenu?.items.count == 3 })
        precondition(normalMenu.items.contains { $0.title == "临时休息" && $0.submenu?.items.count == 4 })
        precondition(normalMenu.items.contains { $0.title == "免打扰" && $0.submenu?.items.count == 5 })
        let prevReason = pauseReason
        pauseReason = .recording
        let pausedMenu = buildStatusMenu()
        precondition(pausedMenu.items.contains { $0.title == "本次忽略（继续计时）" })
        pauseReason = prevReason

        // #9 All 4 offline procedural soundscapes synthesize valid non-empty PCM WAVs
        for pack in SoundPack.allCases {
            precondition(soundSynth.wavData(for: pack).count > 40_000)
        }

        // #4 Smart idle return toast + undo button wiring
        let area = NSRect(x: 0, y: 0, width: 1440, height: 900)
        var undoFired = false
        let prevUndo = returnToast.onUndo
        returnToast.onUndo = { undoFired = true }
        returnToast.show(awayMinutes: 8, in: area, positioner: { _, _ in }, verifying: true)
        precondition(returnToast.titleLabel.stringValue == "已离开 8 分钟")
        returnToast.undoButton.performClick(nil)
        precondition(undoFired)
        returnToast.onUndo = prevUndo

        // Optional native screenshot export for popup visual QA (Taste + Apple Design + Emil)
        if let dir = ProcessInfo.processInfo.environment["INTERLUDE_POPUP_DIR"] {
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            func saveBmp(_ bmp: NSBitmapImageRep?, _ name: String) {
                guard let png = bmp?.representation(using: .png, properties: [:]) else { return }
                try? png.write(to: URL(fileURLWithPath: "\(dir)/\(name)"))
            }
            saveBmp(noticeCard.renderForCapture(seconds: 12, lesson: "远眺放松", dark: true), "notice-dark.png")
            saveBmp(noticeCard.renderForCapture(seconds: 12, lesson: "远眺放松", dark: false), "notice-light.png")
            saveBmp(noticeCard.renderForCapture(seconds: 12, lesson: "远眺放松", dark: true, commitFeedback: .snooze(5)), "notice-confirmed-dark.png")
            saveBmp(noticeCard.renderForCapture(seconds: 12, lesson: "远眺放松", dark: false, commitFeedback: .snooze(5)), "notice-confirmed-light.png")
            saveBmp(renderReminderForCapture(text: "喝口水吧", minutes: 40, kind: .water, dark: true, confirmed: false), "reminder-water-dark.png")
            saveBmp(renderReminderForCapture(text: "喝口水吧", minutes: 40, kind: .water, dark: false, confirmed: false), "reminder-water-light.png")
            saveBmp(renderReminderForCapture(text: "喝口水吧", minutes: 40, kind: .water, dark: true, confirmed: true), "reminder-confirmed-dark.png")
            saveBmp(renderReminderForCapture(text: "喝口水吧", minutes: 40, kind: .water, dark: false, confirmed: true), "reminder-confirmed-light.png")
            saveBmp(returnToast.renderForCapture(awayMinutes: 8, dark: true, confirmed: false), "return-dark.png")
            saveBmp(returnToast.renderForCapture(awayMinutes: 8, dark: false, confirmed: false), "return-light.png")
            saveBmp(returnToast.renderForCapture(awayMinutes: 8, dark: true, confirmed: true), "return-confirmed-dark.png")
            saveBmp(returnToast.renderForCapture(awayMinutes: 8, dark: false, confirmed: true), "return-confirmed-light.png")
        }
        print("PASS: P0/P1 native checks (stealth sharingType=.none on 3 popups, cursor-pill removed, confirm-commit & centered physics, screen recording zero-FP, flow protection, Carbon hotkeys=\(registered), 4 menu states & submenus, 4 soundscapes, smart idle return toast)")
    }

    private func verifyMutedMeetings() {
        let feishu = DesktopMeetings.audioIdentity("/Applications/Lark.app/Contents/Frameworks/Lark Framework.framework/Versions/147/Libraries/video_conference_sdk", bundle: "")
        let dingTalk = DesktopMeetings.audioIdentity("/Applications/DingTalk.app/Contents/Frameworks/DingMeeting.app/Contents/MacOS/DingMeeting", bundle: "com.dingtalk.mac")
        let tencent = DesktopMeetings.audioIdentity("/Applications/TencentMeeting.app/Contents/MacOS/TencentMeeting", bundle: "")
        precondition(feishu == ("com.electron.lark", true) && dingTalk == ("com.dingtalk.meeting", true))
        precondition(tencent.client == "com.tencent.meeting")
        precondition(MeetingAudio.clientName("5ZSL2CJU2T.com.dingtalk.mac.tblive") == nil)
        precondition(MeetingAudio.clientName("com.tencent.meeting.Transcode") == nil)
        let mainFrame = CGRect(x: 0, y: 0, width: 1120, height: 790)
        let secondFrame = CGRect(x: 40, y: 120, width: 930, height: 610)
        let targets: [(MeetingApp, String)] = [(.dingTalk, "5ZSL2CJU2T.com.dingtalk.mac"), (.feishu, "com.electron.lark.helper.renderer"), (.tencent, "com.tencent.meeting")]
        for (app, identifier) in targets {
            let output = MeetingAudio(bundleID: identifier, input: false, output: true)!
            var evidence = DesktopMeetings.observe([:], audio: [output])[app]!
            var state = DesktopCallState()
            precondition(!state.sample(evidence, app: app, now: 0))
            precondition(!state.sample(MeetingEvidence(), app: app, now: 1.5))
            evidence.addWindow(mainFrame, layer: 0, dedicated: false)
            evidence.addWindow(mainFrame, layer: 0, dedicated: false)
            evidence.addWindow(CGRect(x: 0, y: 0, width: 260, height: 70), layer: 0, dedicated: false)
            precondition(evidence.windows.count == 1)
            if app != .tencent {
                for instant in [3.0, 4.5, 6, 7.5, 9] { precondition(!state.sample(evidence, app: app, now: instant)) }
            }
            evidence.addWindow(secondFrame, layer: 0, dedicated: false)
            for instant in [12.0, 13.5, 15, 16.5] { _ = state.sample(evidence, app: app, now: instant) }
            precondition(state.sample(evidence, app: app, now: 18))
            precondition(state.sample(MeetingEvidence(playback: true), app: app, now: 22))
            precondition(state.sample(MeetingEvidence(displayAwake: true), app: app, now: 28))
            precondition(state.sample(MeetingEvidence(), app: app, now: 32))
            precondition(!state.sample(MeetingEvidence(), app: app, now: 37))
        }
        for identifier in ["5ZSL2CJU2T.com.dingtalk.meeting", "5ZSL2CJU2T.com.dingtalk.meetingbuddy", "com.electron.lark", "com.tencent.meeting.services.wmexternal"] {
            let audio = MeetingAudio(bundleID: identifier, input: false, output: true, fromHelper: identifier == "com.electron.lark")!
            var calls = MeetingState()
            let desktop = DesktopMeetings.observe([:], audio: [audio])
            precondition(!calls.sample([audio], desktop: desktop, now: 0))
            precondition(calls.sample([audio], desktop: desktop, now: 3))
            precondition(calls.activeApp == MeetingApp(client: audio.client))
            precondition(!calls.sample([], desktop: [:], now: 12))
            precondition(calls.activeApp == nil)
        }
        var noAudio = MeetingEvidence(conferenceProcess: true)
        precondition(noAudio.confirmationDelay(for: .dingTalk) == nil)
        noAudio.addWindow(secondFrame, layer: 0, dedicated: true)
        precondition(noAudio.confirmationDelay(for: .dingTalk) != nil)
        var floating = MeetingEvidence(playback: true)
        floating.addWindow(CGRect(x: 0, y: 0, width: 320, height: 180), layer: Int(CGWindowLevelForKey(.floatingWindow)), dedicated: false)
        precondition(floating.confirmationDelay(for: .feishu) != nil)
        var independent = MeetingState()
        let unrelated: [MeetingApp: MeetingEvidence] = [.dingTalk: MeetingEvidence(displayAwake: true), .feishu: MeetingEvidence(playback: true)]
        for instant in [0.0, 1.5, 3, 4.5, 6, 7.5] { precondition(!independent.sample([], desktop: unrelated, now: instant)) }
        print("PASS: simulated muted joins in DingTalk, Feishu and Tencent, minimize, exit, isolated apps, duplicate windows and short alerts")
    }

    private func inspectMenuButton(at path: String) {
        guard let button = status?.button, let window = button.window else { return }
        let visible = window.occlusionState.contains(.visible) && window.isVisible && !button.isHiddenOrHasHiddenAncestor
        let minutes = max(0, Int(ceil((reminderAt / 1000 - Date().timeIntervalSince1970) / 60)))
        NSLog("Interlude menu visible=\(visible) frame=\(window.frame) nextReminderMinutes=\(minutes)")
        NSLog("Interlude login item=\(Self.loginState(SMAppService.mainApp.status))")
        guard let bitmap = button.bitmapImageRepForCachingDisplay(in: button.bounds) else { return }
        button.cacheDisplay(in: button.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path), options: .withoutOverwriting)
    }

    private func verifyMenuButton() {
        let launch = NSAppleEventDescriptor(eventClass: kCoreEventClass, eventID: kAEOpenApplication, targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        precondition(!Self.isLoginLaunch(launch))
        launch.setParam(NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
        precondition(Self.isLoginLaunch(launch))
        precondition(Self.loginState(.enabled) == "on" && Self.loginState(.notRegistered) == "off" && Self.loginState(.requiresApproval) == "approval")
        print("PASS: login launch detection and login item states, no registration changes")
        let button = NSButton(frame: NSRect(x: 0, y: 0, width: 30, height: 24))
        configureMenuButton(button)
        precondition(button.image?.isTemplate == true && button.image?.isValid == true)
        precondition(button.title.isEmpty && button.imagePosition == .imageOnly)
        precondition(button.toolTip?.contains(lastText) == true && button.accessibilityLabel() == "间奏")
        precondition(!version.isEmpty && main.title == "间奏")
        precondition(button.target === self && button.action == #selector(menuClick))
        print("PASS: icon-only menu button, timer tooltip and direct panel action")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if !exitingCurtains.isEmpty { finishPendingUncover(restoreMainIfNeeded: false) }
        uncover(animated: false)
        started = false
        pauseReason = .none
        meetingName = ""
        mirroring = false
        webView.loadFileURL(entry, allowingReadAccessTo: entry.deletingLastPathComponent())
    }
}
