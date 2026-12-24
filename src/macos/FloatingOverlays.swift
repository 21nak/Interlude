import AppKit

// =========================================================================
// #7: 4-State Retina Template Menu Bar Icon Renderer
// =========================================================================
enum MenuIconState: String, CaseIterable {
    case focus
    case paused
    case notice
    case outside
}

@MainActor
enum MenuIconRenderer {
    static func icon(for state: MenuIconState) -> NSImage {
        let size = NSSize(width: 22, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            draw(state: state, in: rect, tint: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "间奏"
        return image
    }

    static func draw(state: MenuIconState, in rect: NSRect, tint: NSColor) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        let baseAlpha: CGFloat = state == .outside ? 0.44 : state == .paused ? 0.62 : 1.0

        // Draw crisp ECG / interlude pulse waveform (centered cleanly)
        let pulse = CGMutablePath()
        let ox = rect.minX + 2.0
        let cy = rect.midY
        pulse.move(to: CGPoint(x: ox, y: cy))
        pulse.addLine(to: CGPoint(x: ox + 3.4, y: cy))
        pulse.addLine(to: CGPoint(x: ox + 5.6, y: cy + 5.2))
        pulse.addLine(to: CGPoint(x: ox + 8.6, y: cy - 5.4))
        pulse.addLine(to: CGPoint(x: ox + 11.4, y: cy + 3.6))
        pulse.addLine(to: CGPoint(x: ox + 13.0, y: cy))
        pulse.addLine(to: CGPoint(x: ox + 15.6, y: cy))

        ctx.setStrokeColor(tint.withAlphaComponent(baseAlpha).cgColor)
        ctx.setLineWidth(1.85)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(pulse)
        ctx.strokePath()

        if state == .paused {
            // Clear halo knockout behind tiny bottom-right pause bars for instant 18pt legibility
            let badgeRect = CGRect(x: rect.maxX - 7.6, y: rect.minY + 1.0, width: 6.6, height: 7.4)
            ctx.setBlendMode(.clear)
            ctx.fill(badgeRect)
            ctx.setBlendMode(.normal)

            ctx.setFillColor(tint.withAlphaComponent(1.0).cgColor)
            let bar1 = CGRect(x: rect.maxX - 6.6, y: rect.minY + 1.6, width: 1.8, height: 6.2)
            let bar2 = CGRect(x: rect.maxX - 3.6, y: rect.minY + 1.6, width: 1.8, height: 6.2)
            ctx.addPath(CGPath(roundedRect: bar1, cornerWidth: 0.9, cornerHeight: 0.9, transform: nil))
            ctx.addPath(CGPath(roundedRect: bar2, cornerWidth: 0.9, cornerHeight: 0.9, transform: nil))
            ctx.fillPath()
        } else if state == .notice {
            // Subtle top-right dot signaling upcoming break notice
            let dot = CGRect(x: rect.maxX - 5.8, y: rect.maxY - 6.0, width: 4.4, height: 4.4)
            ctx.setFillColor(tint.withAlphaComponent(1.0).cgColor)
            ctx.fillEllipse(in: dot)
        }
        ctx.restoreGState()
    }
}

// =========================================================================
// #9: Cursor-Side Last-5-Seconds Liquid Glass Micro-Countdown Pill
// =========================================================================
@MainActor
private final class CursorPillContentView: NSView {
    private var progress: CGFloat = 1.0
    private var label: String = "5s · 远眺"
    private var flowWaiting = false
    private var forcedDark: Bool?

    override var isFlipped: Bool { true }

    private var isDarkMode: Bool {
        forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
    }

    func update(progress: CGFloat, label: String, flowWaiting: Bool, dark: Bool? = nil) {
        self.progress = max(0, min(1, progress))
        self.label = label
        self.flowWaiting = flowWaiting
        if let dark { self.forcedDark = dark }
        needsDisplay = true
    }

    func preferredPillWidth() -> CGFloat {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let textW = ceil((label as NSString).size(withAttributes: [.font: font]).width)
        return max(92, min(156, 36 + textW + 14))
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dark = isDarkMode
        let ink = dark
            ? NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 1)
            : NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 1)

        // Mini monochrome circular countdown dial on left
        let cx: CGFloat = 18
        let cy: CGFloat = bounds.midY
        let r: CGFloat = 7.2
        ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.20 : 0.14).cgColor)
        ctx.setLineWidth(1.9)
        ctx.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()

        let arcFrac: CGFloat = flowWaiting ? 0.28 : progress
        if arcFrac > 0.01 {
            let startA = -CGFloat.pi / 2
            let endA = startA + arcFrac * CGFloat.pi * 2
            ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.92 : 0.88).cgColor)
            ctx.setLineWidth(1.95)
            ctx.setLineCap(.round)
            ctx.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: startA, endAngle: endA, clockwise: false)
            ctx.strokePath()
        }
        ctx.setFillColor(ink.withAlphaComponent(dark ? 0.92 : 0.88).cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - 1.5, y: cy - 1.5, width: 3, height: 3))

        // Crisp text label
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: ink.withAlphaComponent(dark ? 0.95 : 0.92)
        ]
        let sz = (label as NSString).size(withAttributes: attrs)
        let textRect = NSRect(x: 33, y: round((bounds.height - sz.height) / 2), width: max(0, bounds.width - 42), height: ceil(sz.height))
        (label as NSString).draw(in: textRect, withAttributes: attrs)
    }
}

@MainActor
final class CursorCountdownController {
    let panel: NSPanel
    let hostView = NSView(frame: .zero)
    let glass = ReminderGlassSurface(frame: .zero)
    private let content = CursorPillContentView(frame: .zero)
    private var followTimer: Timer?
    private var currentOrigin: NSPoint?
    private let pad: CGFloat = 8
    private let pillHeight: CGFloat = 32

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 120, height: 48), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.sharingType = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hostView.wantsLayer = true
        panel.contentView = hostView

        glass.cornerRadiusValue = pillHeight / 2
        hostView.addSubview(glass)
        glass.addSubview(content)
    }

    var isVisible: Bool { panel.isVisible }

    func setHideInScreenCapture(_ hide: Bool) {
        panel.sharingType = hide ? .none : .readOnly
    }

    static func shortLessonName(_ lesson: String) -> String {
        if lesson.contains("远眺") { return "远眺" }
        if lesson.contains("勾脚") { return "勾脚" }
        if lesson.contains("盆底") { return "轻提" }
        if lesson.contains("双肩") { return "耸肩" }
        if lesson.contains("手指") { return "手指" }
        return String(lesson.prefix(2))
    }

    /// Clamps cursor-side pill inside active screen visibleFrame so it never gets clipped by edges.
    static func clampedOrigin(mouse: NSPoint, size: NSSize, visibleFrame: NSRect) -> NSPoint {
        var x = mouse.x + 18
        var y = mouse.y - 24 - size.height
        if x + size.width > visibleFrame.maxX - 8 {
            x = mouse.x - 18 - size.width
        }
        if y < visibleFrame.minY + 8 {
            y = mouse.y + 18
        }
        x = max(visibleFrame.minX + 8, min(visibleFrame.maxX - size.width - 8, x))
        y = max(visibleFrame.minY + 8, min(visibleFrame.maxY - size.height - 8, y))
        return NSPoint(x: round(x), y: round(y))
    }

    func update(seconds: Int, total: Int, lesson: String, flowWaiting: Bool, verifying: Bool) {
        let label = flowWaiting ? "等待停手" : "\(max(1, seconds))s · \(Self.shortLessonName(lesson))"
        let frac = flowWaiting ? 0.28 : CGFloat(max(0, seconds)) / CGFloat(max(1, min(5, total)))
        content.update(progress: frac, label: label, flowWaiting: flowWaiting)

        let pillW = content.preferredPillWidth()
        let totalW = pillW + pad * 2
        let totalH = pillHeight + pad * 2
        if abs(panel.frame.width - totalW) > 1 || abs(panel.frame.height - totalH) > 1 {
            panel.setContentSize(NSSize(width: totalW, height: totalH))
        }
        hostView.frame = NSRect(x: 0, y: 0, width: totalW, height: totalH)
        glass.frame = NSRect(x: pad, y: pad, width: pillW, height: pillHeight)
        glass.cornerRadiusValue = pillHeight / 2
        content.frame = NSRect(x: 0, y: 0, width: pillW, height: pillHeight)
        glass.updateAppearanceColors()

        guard !verifying else { return }
        if !panel.isVisible {
            let target = targetOrigin()
            currentOrigin = target
            panel.setFrameOrigin(target)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.18
                panel.animator().alphaValue = 1
            }
            startFollowing()
        }
    }

    func hide() {
        followTimer?.invalidate()
        followTimer = nil
        currentOrigin = nil
        if panel.isVisible {
            panel.orderOut(nil)
            panel.alphaValue = 1
        }
    }

    private func targetOrigin() -> NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let area = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return Self.clampedOrigin(mouse: mouse, size: panel.frame.size, visibleFrame: area)
    }

    private func startFollowing() {
        followTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 45.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.stepFollow() }
        }
        RunLoop.main.add(timer, forMode: .common)
        followTimer = timer
    }

    private func stepFollow() {
        guard panel.isVisible else { hide(); return }
        let target = targetOrigin()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            currentOrigin = target
            panel.setFrameOrigin(target)
            return
        }
        let prev = currentOrigin ?? target
        let next = NSPoint(
            x: prev.x + (target.x - prev.x) * 0.34,
            y: prev.y + (target.y - prev.y) * 0.34
        )
        currentOrigin = next
        panel.setFrameOrigin(NSPoint(x: round(next.x), y: round(next.y)))
    }

    func renderForCapture(seconds: Int, lesson: String, flowWaiting: Bool, dark: Bool) -> NSBitmapImageRep? {
        hostView.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        update(seconds: seconds, total: 5, lesson: lesson, flowWaiting: flowWaiting, verifying: true)
        content.update(progress: flowWaiting ? 0.28 : CGFloat(seconds) / 5.0, label: flowWaiting ? "等待停手" : "\(seconds)s · \(Self.shortLessonName(lesson))", flowWaiting: flowWaiting, dark: dark)
        glass.updateAppearanceColors()
        hostView.layoutSubtreeIfNeeded()
        guard let bitmap = hostView.bitmapImageRepForCachingDisplay(in: hostView.bounds) else { return nil }
        hostView.cacheDisplay(in: hostView.bounds, to: bitmap)
        hostView.appearance = nil
        return bitmap
    }
}

// =========================================================================
// #4: Smart Idle Return Liquid Glass Toast (Zero Modal, 6s Auto-Fade + Undo)
// =========================================================================
@MainActor
private final class ReturnCheckGlyphView: NSView {
    private var forcedDark: Bool?
    func setDark(_ dark: Bool?) { forcedDark = dark; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dark = forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let ink = dark
            ? NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 1)
            : NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 1)

        let cx = bounds.midX
        let cy = bounds.midY
        let r: CGFloat = 11.5
        ctx.setFillColor(ink.withAlphaComponent(dark ? 0.10 : 0.06).cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.34 : 0.24).cgColor)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))

        ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.94 : 0.90).cgColor)
        ctx.setLineWidth(1.9)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.move(to: CGPoint(x: cx - 4.8, y: cy - 0.1))
        ctx.addLine(to: CGPoint(x: cx - 1.3, y: cy - 3.5))
        ctx.addLine(to: CGPoint(x: cx + 5.2, y: cy + 3.4))
        ctx.strokePath()
    }
}

@MainActor
final class ReturnToastController {
    static let cardSize = NSSize(width: 392, height: 66)
    static let pad: CGFloat = 10
    static let panelSize = NSSize(width: cardSize.width + pad * 2, height: cardSize.height + pad * 2)

    let panel: NSPanel
    let host = ReminderHostView(frame: NSRect(origin: .zero, size: panelSize))
    let glass = ReminderGlassSurface(frame: NSRect(x: pad, y: pad, width: cardSize.width, height: cardSize.height))
    private let glyph = ReturnCheckGlyphView(frame: NSRect(x: 15, y: 19, width: 28, height: 28))
    let titleLabel = NSTextField(labelWithString: "")
    let detailLabel = NSTextField(labelWithString: "视为完成休息，已开启新一轮")
    let undoButton = NoticeGlassPillButton(style: .primary)
    private var hovered = false
    private var expiry = Date.distantPast
    var onUndo: (() -> Void)?

    init() {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.panelSize), styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.sharingType = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        host.wantsLayer = true
        host.onHoverChanged = { [weak self] inside in
            guard let self else { return }
            self.hovered = inside
            if !inside && self.panel.isVisible {
                self.expiry = max(self.expiry, Date().addingTimeInterval(2.0))
            }
        }
        host.onAppearanceChanged = { [weak self] in self?.updateColors() }
        panel.contentView = host

        glass.cornerRadiusValue = 22
        host.addSubview(glass)
        glass.addSubview(glyph)

        titleLabel.font = .systemFont(ofSize: 13.5, weight: .semibold)
        titleLabel.frame = NSRect(x: 52, y: 35, width: 204, height: 18)
        glass.addSubview(titleLabel)

        detailLabel.font = .systemFont(ofSize: 11.5, weight: .regular)
        detailLabel.frame = NSRect(x: 52, y: 15, width: 204, height: 16)
        glass.addSubview(detailLabel)

        undoButton.title = "改回继续原计时"
        undoButton.frame = NSRect(x: 262, y: 17, width: 116, height: 32)
        undoButton.target = self
        undoButton.action = #selector(handleUndo)
        glass.addSubview(undoButton)
        updateColors()
    }

    var isVisible: Bool { panel.isVisible }

    func setHideInScreenCapture(_ hide: Bool) {
        panel.sharingType = hide ? .none : .readOnly
    }

    @objc private func handleUndo() {
        dismiss()
        onUndo?()
    }

    func updateColors(dark explicitDark: Bool? = nil) {
        let dark = explicitDark ?? (host.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        if dark {
            titleLabel.textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.96)
            detailLabel.textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.64)
        } else {
            titleLabel.textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.94)
            detailLabel.textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.60)
        }
        glass.updateAppearanceColors()
        glyph.setDark(dark)
        undoButton.updateStyle(dark: dark)
    }

    func show(awayMinutes: Int, in frame: NSRect, positioner: (NSPanel, NSRect) -> Void, verifying: Bool) {
        hovered = false
        titleLabel.stringValue = "已离开 \(max(1, awayMinutes)) 分钟"
        detailLabel.stringValue = "视为完成休息，已开启新一轮"
        updateColors()
        expiry = Date().addingTimeInterval(6.0)
        guard !verifying else { return }
        positioner(panel, frame)
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduced {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        } else {
            let target = panel.frame
            panel.setFrameOrigin(NSPoint(x: target.origin.x, y: target.origin.y + 8))
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.28
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                panel.animator().alphaValue = 1
                panel.animator().setFrameOrigin(target.origin)
            }
        }
    }

    func tickExpiry() {
        if panel.isVisible && !hovered && Date() >= expiry {
            dismiss()
        }
    }

    func dismiss() {
        hovered = false
        if panel.isVisible {
            panel.orderOut(nil)
            panel.alphaValue = 1
        }
    }

    func renderForCapture(awayMinutes: Int, dark: Bool) -> NSBitmapImageRep? {
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        titleLabel.stringValue = "已离开 \(awayMinutes) 分钟"
        detailLabel.stringValue = "视为完成休息，已开启新一轮"
        updateColors(dark: dark)
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        host.appearance = nil
        return bitmap
    }
}
