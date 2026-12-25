import AppKit
import QuartzCore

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
            let dot = CGRect(x: rect.maxX - 5.8, y: rect.maxY - 6.0, width: 4.4, height: 4.4)
            ctx.setFillColor(tint.withAlphaComponent(1.0).cgColor)
            ctx.fillEllipse(in: dot)
        }
        ctx.restoreGState()
    }
}

// =========================================================================
// #4: Smart Idle Return Liquid Glass Toast (Zero Modal, 6s Auto-Fade + Undo)
// =========================================================================
@MainActor
private final class ReturnCheckGlyphView: NSView {
    private var forcedDark: Bool?
    var confirmed = false

    func setState(dark: Bool?, confirmed: Bool = false) {
        if let dark { forcedDark = dark }
        self.confirmed = confirmed
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dark = forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let ink = dark
            ? NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 1)
            : NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 1)

        let cx = bounds.midX
        let cy = bounds.midY
        let r: CGFloat = 13.0
        if confirmed {
            let fill = dark
                ? NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.94)
                : NSColor(srgbRed: 22/255, green: 24/255, blue: 29/255, alpha: 0.92)
            let check = dark
                ? NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.96)
                : NSColor(srgbRed: 252/255, green: 251/255, blue: 248/255, alpha: 0.98)
            ctx.setFillColor(fill.cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            ctx.setStrokeColor(check.cgColor)
            ctx.setLineWidth(2.1)
        } else {
            ctx.setFillColor(ink.withAlphaComponent(dark ? 0.11 : 0.055).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.28 : 0.18).cgColor)
            ctx.setLineWidth(1.0)
            ctx.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.96 : 0.92).cgColor)
            ctx.setLineWidth(2.0)
        }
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
    static let cardSize = NSSize(width: 400, height: 70)
    static let pad: CGFloat = 12
    static let panelSize = NSSize(width: cardSize.width + pad * 2, height: cardSize.height + pad * 2)

    let panel: NSPanel
    let host = ReminderHostView(frame: NSRect(origin: .zero, size: panelSize))
    let glass = ReminderGlassSurface(frame: NSRect(x: pad, y: pad, width: cardSize.width, height: cardSize.height))
    private let glyph = ReturnCheckGlyphView(frame: NSRect(x: 16, y: 20, width: 30, height: 30))
    let titleLabel = NSTextField(labelWithString: "")
    let detailLabel = NSTextField(labelWithString: "视为完成休息，已开启新一轮")
    let undoButton = NoticeGlassPillButton(style: .primary)
    private var hovered = false
    private var expiry = Date.distantPast
    private var totalDuration: TimeInterval = 6.0
    private var animGen = 0
    private var dismissing = false
    private var verifyingMode = false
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
            guard let self, !self.dismissing else { return }
            self.hovered = inside
            self.glass.updateAppearanceColors(highlighted: inside)
            if !inside && self.panel.isVisible {
                self.expiry = max(self.expiry, Date().addingTimeInterval(2.0))
            }
        }
        host.onAppearanceChanged = { [weak self] in self?.updateColors() }
        panel.contentView = host

        glass.cornerRadiusValue = 24
        host.addSubview(glass)
        glass.addSubview(glyph)

        titleLabel.font = .systemFont(ofSize: 13.5, weight: .semibold)
        titleLabel.frame = NSRect(x: 56, y: 37, width: 208, height: 18)
        glass.addSubview(titleLabel)

        detailLabel.font = .systemFont(ofSize: 11.5, weight: .regular)
        detailLabel.frame = NSRect(x: 56, y: 17, width: 208, height: 16)
        glass.addSubview(detailLabel)

        undoButton.title = "改回继续原计时"
        undoButton.frame = NSRect(x: 268, y: 19, width: 116, height: 32)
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
        guard !dismissing else { return }
        onUndo?()
        if verifyingMode {
            dismiss(animated: false)
            return
        }
        dismissWithConfirm()
    }

    func updateColors(dark explicitDark: Bool? = nil) {
        let dark = explicitDark ?? (host.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        if dark {
            titleLabel.textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.96)
            detailLabel.textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.66)
        } else {
            titleLabel.textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.94)
            detailLabel.textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.62)
        }
        glass.updateAppearanceColors(highlighted: hovered, dark: dark)
        glyph.setState(dark: dark, confirmed: glyph.confirmed)
        undoButton.updateStyle(dark: dark)
    }

    func show(awayMinutes: Int, in frame: NSRect, positioner: (NSPanel, NSRect) -> Void, verifying: Bool) {
        verifyingMode = verifying
        animGen &+= 1
        dismissing = false
        hovered = false
        panel.ignoresMouseEvents = false
        undoButton.title = "改回继续原计时"
        undoButton.setCommitted(false, animated: false)
        glyph.setState(dark: nil, confirmed: false)
        GlassMotion.resetTransform(on: host)
        titleLabel.stringValue = "已离开 \(max(1, awayMinutes)) 分钟"
        detailLabel.stringValue = "视为完成休息，已开启新一轮"
        totalDuration = 6.0
        expiry = Date().addingTimeInterval(totalDuration)
        glass.setProgress(1.0, animated: false)
        updateColors()
        guard !verifying else { return }
        positioner(panel, frame)
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduced {
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        } else {
            let target = panel.frame
            panel.setFrameOrigin(NSPoint(x: target.origin.x, y: target.origin.y + 10))
            panel.alphaValue = 0
            GlassMotion.animateTransform(on: host, scale: 0.95, duration: 0)
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.30
                ctx.timingFunction = GlassMotion.easeOut
                panel.animator().alphaValue = 1
                panel.animator().setFrameOrigin(target.origin)
            }
            GlassMotion.animateTransform(on: host, scale: 1.0, duration: 0.30, timing: GlassMotion.easeOut)
        }
    }

    func tickExpiry() {
        guard panel.isVisible, !dismissing else { return }
        if !hovered {
            let left = expiry.timeIntervalSinceNow
            if left <= 0 {
                dismiss(animated: true)
            } else {
                glass.setProgress(CGFloat(left / max(1, totalDuration)), animated: true)
            }
        }
    }

    private func dismissWithConfirm() {
        dismissing = true
        hovered = false
        panel.ignoresMouseEvents = true
        animGen &+= 1
        let gen = animGen
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        undoButton.title = "已恢复计时"
        undoButton.setCommitted(true, animated: !reduced)
        glyph.setState(dark: nil, confirmed: true)
        titleLabel.stringValue = "已恢复原专注计时"
        detailLabel.stringValue = "继续从离席前的剩余时间倒数"
        glass.setProgress(1.0, animated: !reduced)

        let holdDelay: TimeInterval = reduced ? 0.14 : 0.20
        DispatchQueue.main.asyncAfter(deadline: .now() + holdDelay) { [weak self] in
            guard let self, self.animGen == gen else { return }
            self.finishGlideOut(gen: gen, duration: reduced ? 0.16 : 0.22, reduced: reduced)
        }
    }

    func dismiss(animated: Bool = true) {
        hovered = false
        guard panel.isVisible else {
            dismissing = false
            panel.ignoresMouseEvents = false
            return
        }
        animGen &+= 1
        let gen = animGen
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !animated || verifyingMode {
            dismissing = false
            panel.ignoresMouseEvents = false
            GlassMotion.resetTransform(on: host)
            panel.orderOut(nil)
            panel.alphaValue = 1
            return
        }
        dismissing = true
        panel.ignoresMouseEvents = true
        finishGlideOut(gen: gen, duration: reduced ? 0.16 : 0.24, reduced: reduced)
    }

    private func finishGlideOut(gen: Int, duration: TimeInterval, reduced: Bool) {
        let origin = panel.frame.origin
        if !reduced {
            GlassMotion.animateTransform(on: host, scale: 0.96, duration: duration, timing: GlassMotion.easeDismiss)
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = duration
            ctx.timingFunction = GlassMotion.easeDismiss
            panel.animator().alphaValue = 0
            if !reduced {
                panel.animator().setFrameOrigin(NSPoint(x: origin.x, y: origin.y + 10))
            }
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.animGen == gen else { return }
                self.dismissing = false
                self.panel.ignoresMouseEvents = false
                GlassMotion.resetTransform(on: self.host)
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
            }
        })
    }

    func renderForCapture(awayMinutes: Int, dark: Bool, confirmed: Bool = false) -> NSBitmapImageRep? {
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        if confirmed {
            titleLabel.stringValue = "已恢复原专注计时"
            detailLabel.stringValue = "继续从离席前的剩余时间倒数"
            undoButton.title = "已恢复计时"
            undoButton.setCommitted(true, animated: false)
            glyph.setState(dark: dark, confirmed: true)
            glass.setProgress(1.0, animated: false)
        } else {
            titleLabel.stringValue = "已离开 \(awayMinutes) 分钟"
            detailLabel.stringValue = "视为完成休息，已开启新一轮"
            undoButton.title = "改回继续原计时"
            undoButton.setCommitted(false, animated: false)
            glyph.setState(dark: dark, confirmed: false)
            glass.setProgress(0.76, animated: false)
        }
        updateColors(dark: dark)
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        undoButton.setCommitted(false, animated: false)
        glyph.setState(dark: nil, confirmed: false)
        host.appearance = nil
        return bitmap
    }
}
