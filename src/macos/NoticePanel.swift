import AppKit
import QuartzCore

enum NoticePillStyle {
    case primary
    case secondary
    case ghost
}

enum NoticeCommitFeedback {
    case snooze(Int)
    case skip
    case startNow
}

@MainActor
final class NoticeGlassPillButton: NSButton {
    let pillStyle: NoticePillStyle
    private var tracking: NSTrackingArea?
    private var hovered = false
    private var pressed = false
    private(set) var committed = false
    private var forcedDark: Bool?
    private var labelText = ""

    override var title: String {
        get { labelText }
        set {
            labelText = newValue
            super.title = ""
            setAccessibilityTitle(newValue)
            needsDisplay = true
        }
    }

    init(style: NoticePillStyle, frame: NSRect = .zero) {
        self.pillStyle = style
        super.init(frame: frame)
        isBordered = false
        super.title = ""
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    private var isDarkMode: Bool {
        forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
    }

    private var labelFont: NSFont {
        switch pillStyle {
        case .primary:   return .systemFont(ofSize: 12.5, weight: .semibold)
        case .secondary: return .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        case .ghost:     return .systemFont(ofSize: 11.5, weight: .medium)
        }
    }

    override var fittingSize: NSSize {
        let s = (labelText as NSString).size(withAttributes: [.font: labelFont])
        let padX: CGFloat = pillStyle == .ghost ? 16 : 22
        return NSSize(width: ceil(s.width) + padX, height: max(25, ceil(s.height) + 11))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func setCommitted(_ active: Bool, animated: Bool = true) {
        committed = active
        needsDisplay = true
        if active && animated {
            GlassMotion.animateSpringPop(on: self, fromScale: 0.95, toScale: 1.0, damping: 16, stiffness: 360)
        } else if !active {
            hovered = false
            pressed = false
            GlassMotion.resetTransform(on: self)
        }
    }

    func updateStyle(dark explicitDark: Bool? = nil) {
        if let explicitDark { forcedDark = explicitDark }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, bounds.width > 2, bounds.height > 2 else { return }
        let dark = isDarkMode
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let r = rect.height / 2
        let path = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
        let cs = CGColorSpaceCreateDeviceRGB()

        let topColor: NSColor
        let botColor: NSColor
        let topSheen: CGFloat
        let strokeColor: NSColor
        let textColor: NSColor

        if committed {
            // Unmistakable Apple tactile commit state: clean neutral polarity inversion
            if dark {
                topColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.96)
                botColor = NSColor(srgbRed: 238/255, green: 237/255, blue: 233/255, alpha: 0.92)
                topSheen = 0.25
                strokeColor = NSColor.white.withAlphaComponent(0.95)
                textColor = NSColor(srgbRed: 16/255, green: 18/255, blue: 22/255, alpha: 0.96)
            } else {
                topColor = NSColor(srgbRed: 28/255, green: 31/255, blue: 37/255, alpha: 0.94)
                botColor = NSColor(srgbRed: 16/255, green: 18/255, blue: 22/255, alpha: 0.96)
                topSheen = 0.16
                strokeColor = NSColor.black.withAlphaComponent(0.28)
                textColor = NSColor(srgbRed: 252/255, green: 251/255, blue: 248/255, alpha: 0.98)
            }
        } else {
            switch pillStyle {
            case .primary:
                if dark {
                    topColor = NSColor.white.withAlphaComponent(pressed ? 0.22 : hovered ? 0.34 : 0.26)
                    botColor = NSColor.white.withAlphaComponent(pressed ? 0.14 : hovered ? 0.23 : 0.16)
                    topSheen = hovered ? 0.20 : 0.14
                    strokeColor = NSColor.white.withAlphaComponent(hovered ? 0.46 : 0.34)
                    textColor = NSColor(srgbRed: 252/255, green: 251/255, blue: 248/255, alpha: 0.98)
                } else {
                    topColor = NSColor(srgbRed: 22/255, green: 26/255, blue: 32/255, alpha: pressed ? 0.15 : hovered ? 0.12 : 0.085)
                    botColor = NSColor(srgbRed: 22/255, green: 26/255, blue: 32/255, alpha: pressed ? 0.20 : hovered ? 0.16 : 0.125)
                    topSheen = 0.38
                    strokeColor = NSColor(srgbRed: 22/255, green: 26/255, blue: 32/255, alpha: hovered ? 0.24 : 0.16)
                    textColor = NSColor(srgbRed: 16/255, green: 18/255, blue: 22/255, alpha: 0.96)
                }
            case .secondary:
                if dark {
                    topColor = NSColor.white.withAlphaComponent(pressed ? 0.15 : hovered ? 0.18 : 0.095)
                    botColor = NSColor.white.withAlphaComponent(pressed ? 0.09 : hovered ? 0.12 : 0.045)
                    topSheen = hovered ? 0.12 : 0.07
                    strokeColor = NSColor.white.withAlphaComponent(hovered ? 0.36 : 0.21)
                    textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: hovered ? 0.98 : 0.90)
                } else {
                    let a: CGFloat = pressed ? 0.11 : hovered ? 0.08 : 0.03
                    topColor = NSColor(srgbRed: 22/255, green: 26/255, blue: 32/255, alpha: a * 0.55)
                    botColor = NSColor(srgbRed: 22/255, green: 26/255, blue: 32/255, alpha: a)
                    topSheen = 0.28
                    strokeColor = NSColor(srgbRed: 22/255, green: 26/255, blue: 32/255, alpha: hovered ? 0.22 : 0.13)
                    textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: hovered ? 0.96 : 0.86)
                }
            case .ghost:
                let fillA: CGFloat = dark ? (pressed ? 0.16 : hovered ? 0.11 : 0) : (pressed ? 0.11 : hovered ? 0.07 : 0)
                let base = dark ? NSColor.white : NSColor(srgbRed: 22/255, green: 26/255, blue: 32/255, alpha: 1)
                topColor = base.withAlphaComponent(fillA)
                botColor = base.withAlphaComponent(fillA)
                topSheen = 0
                strokeColor = hovered
                    ? base.withAlphaComponent(dark ? 0.20 : 0.12)
                    : .clear
                textColor = dark
                    ? NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: hovered ? 0.95 : 0.64)
                    : NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: hovered ? 0.90 : 0.56)
            }
        }

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        if let grad = CGGradient(colorsSpace: cs, colors: [topColor.cgColor, botColor.cgColor] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        }
        if topSheen > 0, let sheen = CGGradient(colorsSpace: cs, colors: [NSColor.white.withAlphaComponent(topSheen).cgColor, NSColor.clear.cgColor] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(sheen, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.46), options: [])
        }
        ctx.restoreGState()

        if strokeColor.alphaComponent > 0 {
            ctx.setStrokeColor(strokeColor.cgColor)
            ctx.setLineWidth(0.85)
            ctx.addPath(path)
            ctx.strokePath()
        }

        let attrs: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: textColor]
        let size = (labelText as NSString).size(withAttributes: attrs)
        let textRect = NSRect(
            x: round((bounds.width - size.width) / 2),
            y: round((bounds.height - size.height) / 2),
            width: ceil(size.width),
            height: ceil(size.height)
        )
        (labelText as NSString).draw(in: textRect, withAttributes: attrs)
    }

    override func mouseEntered(with event: NSEvent) {
        guard !committed else { return }
        hovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        guard !committed else { return }
        hovered = false
        pressed = false
        GlassMotion.animateTransform(on: self, scale: 1.0, duration: 0.14)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        guard !committed else { return }
        pressed = true
        needsDisplay = true
        // Emil Design Eng + Apple Design §1: instant centered 0.96 scale on pointer-down
        GlassMotion.animateTransform(on: self, scale: 0.96, duration: 0.09)
        super.mouseDown(with: event)
        pressed = false
        if !committed {
            GlassMotion.animateTransform(on: self, scale: 1.0, duration: 0.14)
        }
        needsDisplay = true
    }
}

@MainActor
final class NoticeDialView: NSView {
    private var progress: CGFloat = 1.0
    private var targetProgress: CGFloat = 1.0
    private var link: CADisplayLink?
    private var reducedMotion = false
    private(set) var confirmed = false
    private var forcedDark: Bool?
    private let rippleLayer = CAShapeLayer()

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        setAccessibilityElement(false)
        rippleLayer.fillColor = nil
        rippleLayer.lineWidth = 1.4
        rippleLayer.opacity = 0
        layer?.addSublayer(rippleLayer)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        rippleLayer.frame = bounds
        rippleLayer.path = CGPath(ellipseIn: bounds.insetBy(dx: 1.5, dy: 1.5), transform: nil)
    }

    func setDark(_ dark: Bool?) {
        forcedDark = dark
        needsDisplay = true
    }

    func setConfirmed(_ value: Bool, animated: Bool = true) {
        confirmed = value
        if value {
            stop()
            needsDisplay = true
            if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                GlassMotion.animateSpringPop(on: self, fromScale: 0.88, toScale: 1.0, damping: 14, stiffness: 360)
                let dark = forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
                rippleLayer.removeAllAnimations()
                rippleLayer.strokeColor = (dark ? NSColor.white : NSColor(srgbRed: 20/255, green: 24/255, blue: 30/255, alpha: 1))
                    .withAlphaComponent(dark ? 0.50 : 0.30).cgColor
                let scaleA = CABasicAnimation(keyPath: "transform")
                scaleA.fromValue = NSValue(caTransform3D: GlassMotion.centeredTransform(bounds: bounds, scale: 1.0))
                scaleA.toValue = NSValue(caTransform3D: GlassMotion.centeredTransform(bounds: bounds, scale: 1.38))
                let fadeA = CABasicAnimation(keyPath: "opacity")
                fadeA.fromValue = 0.58
                fadeA.toValue = 0.0
                let g = CAAnimationGroup()
                g.animations = [scaleA, fadeA]
                g.duration = 0.28
                g.timingFunction = GlassMotion.easeOut
                rippleLayer.opacity = 0
                rippleLayer.add(g, forKey: "dialConfirmRipple")
            }
        } else {
            rippleLayer.removeAllAnimations()
            rippleLayer.opacity = 0
            GlassMotion.resetTransform(on: self)
            needsDisplay = true
        }
    }

    func setProgress(_ value: CGFloat, animated: Bool) {
        let clamped = max(0, min(1, value))
        reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        targetProgress = clamped
        if !animated || reducedMotion {
            progress = clamped
            stop()
            needsDisplay = true
            return
        }
        if abs(progress - targetProgress) < 0.002 {
            progress = targetProgress
            needsDisplay = true
            return
        }
        if link == nil {
            let driver = displayLink(target: self, selector: #selector(step))
            driver.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            driver.add(to: .main, forMode: .common)
            link = driver
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ driver: CADisplayLink) {
        let diff = targetProgress - progress
        if abs(diff) < 0.003 {
            progress = targetProgress
            stop()
        } else {
            progress += diff * 0.22
        }
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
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
        let outerR = min(bounds.width, bounds.height) / 2 - 1.5

        if confirmed {
            // Crisp polarity-inverted confirmation badge inside the exact same dial geometry
            let fill = dark
                ? NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.94)
                : NSColor(srgbRed: 22/255, green: 24/255, blue: 29/255, alpha: 0.92)
            let checkInk = dark
                ? NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.96)
                : NSColor(srgbRed: 252/255, green: 251/255, blue: 248/255, alpha: 0.98)
            ctx.setFillColor(fill.cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - outerR, y: cy - outerR, width: outerR * 2, height: outerR * 2))

            ctx.setStrokeColor(checkInk.cgColor)
            ctx.setLineWidth(2.3)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            // Flipped coordinates: +y is downward
            ctx.move(to: CGPoint(x: cx - 6.0, y: cy + 0.3))
            ctx.addLine(to: CGPoint(x: cx - 1.7, y: cy + 4.7))
            ctx.addLine(to: CGPoint(x: cx + 6.4, y: cy - 4.1))
            ctx.strokePath()
            return
        }

        // Subtle frosted dial face
        ctx.setFillColor(ink.withAlphaComponent(dark ? 0.085 : 0.055).cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - outerR, y: cy - outerR, width: outerR * 2, height: outerR * 2))

        // Delicate 12-hour ticks
        ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.24 : 0.18).cgColor)
        ctx.setLineCap(.round)
        for i in 0..<12 {
            let angle = CGFloat(i) * (.pi / 6) - .pi / 2
            let major = i % 3 == 0
            let r0 = outerR - (major ? 4.6 : 3.3)
            let r1 = outerR - 1.6
            ctx.setLineWidth(major ? 1.2 : 0.85)
            ctx.move(to: CGPoint(x: cx + cos(angle) * r0, y: cy + sin(angle) * r0))
            ctx.addLine(to: CGPoint(x: cx + cos(angle) * r1, y: cy + sin(angle) * r1))
            ctx.strokePath()
        }

        let ringR = outerR - 0.5
        ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.14 : 0.11).cgColor)
        ctx.setLineWidth(2.15)
        ctx.addArc(center: CGPoint(x: cx, y: cy), radius: ringR, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()

        if progress > 0.005 {
            let startAngle = -CGFloat.pi / 2
            let endAngle = startAngle + progress * CGFloat.pi * 2
            ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.92 : 0.88).cgColor)
            ctx.setLineWidth(2.25)
            ctx.setLineCap(.round)
            ctx.addArc(center: CGPoint(x: cx, y: cy), radius: ringR, startAngle: startAngle, endAngle: endAngle, clockwise: false)
            ctx.strokePath()

            let handLen = outerR - 7.0
            ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.94 : 0.90).cgColor)
            ctx.setLineWidth(1.7)
            ctx.move(to: CGPoint(x: cx, y: cy))
            ctx.addLine(to: CGPoint(x: cx + cos(endAngle) * handLen, y: cy + sin(endAngle) * handLen))
            ctx.strokePath()
        }

        ctx.setFillColor(ink.withAlphaComponent(dark ? 0.96 : 0.92).cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - 2.0, y: cy - 2.0, width: 4.0, height: 4.0))
    }
}

@MainActor
final class NoticeCardHostView: NSView {
    static let cardSize = NSSize(width: 380, height: 118)
    static let pad: CGFloat = 12
    static let panelSize = NSSize(width: cardSize.width + pad * 2, height: cardSize.height + pad * 2)

    let glass = ReminderGlassSurface(frame: .zero)
    let dial = NoticeDialView(frame: .zero)
    let countdownLabel = NSTextField(labelWithString: "00:15")
    let detailLabel = NSTextField(labelWithString: "")
    let skipButton = NoticeGlassPillButton(style: .ghost)
    let primaryButton = NoticeGlassPillButton(style: .primary)
    let snoozeButtons: [NoticeGlassPillButton] = [
        NoticeGlassPillButton(style: .secondary),
        NoticeGlassPillButton(style: .secondary),
        NoticeGlassPillButton(style: .secondary)
    ]
    private(set) var snoozeMinutes: [Int] = [1, 5, 15]
    private var tracking: NSTrackingArea?
    private var cardHovered = false
    private var forcedDark: Bool?

    var onStartNow: (() -> Void)?
    var onSkip: (() -> Void)?
    var onSnooze: ((Int) -> Void)?

    static func snoozeTiers(for defaultSnooze: Int) -> [Int] {
        let clamped = max(1, min(60, defaultSnooze))
        if clamped == 1 || clamped == 15 { return [1, 5, 15] }
        if clamped < 15 { return [1, clamped, 15] }
        return [1, 5, clamped]
    }

    override init(frame: NSRect) {
        super.init(frame: NSRect(origin: .zero, size: Self.panelSize))
        wantsLayer = true

        glass.cornerRadiusValue = 24
        glass.frame = NSRect(x: Self.pad, y: Self.pad, width: Self.cardSize.width, height: Self.cardSize.height)
        addSubview(glass)

        dial.frame = NSRect(x: 18, y: 61, width: 40, height: 40)
        glass.addSubview(dial)

        countdownLabel.font = .monospacedDigitSystemFont(ofSize: 21, weight: .semibold)
        countdownLabel.lineBreakMode = .byTruncatingTail
        countdownLabel.frame = NSRect(x: 70, y: 78, width: 236, height: 25)
        glass.addSubview(countdownLabel)

        detailLabel.font = .systemFont(ofSize: 12.5, weight: .regular)
        detailLabel.lineBreakMode = .byTruncatingTail
        detailLabel.frame = NSRect(x: 70, y: 58, width: 292, height: 17)
        glass.addSubview(detailLabel)

        skipButton.title = "跳过"
        skipButton.toolTip = "跳过本轮休息，直接开始新一轮专注"
        skipButton.frame = NSRect(x: 314, y: 78, width: 48, height: 25)
        skipButton.target = self
        skipButton.action = #selector(handleSkip)
        glass.addSubview(skipButton)

        primaryButton.title = "立即休息"
        primaryButton.frame = NSRect(x: 18, y: 15, width: 108, height: 32)
        primaryButton.target = self
        primaryButton.action = #selector(handleStartNow)
        glass.addSubview(primaryButton)

        for (idx, btn) in snoozeButtons.enumerated() {
            btn.tag = idx
            btn.frame = NSRect(x: 132 + CGFloat(idx) * 78, y: 15, width: 72, height: 32)
            btn.target = self
            btn.action = #selector(handleSnooze(_:))
            glass.addSubview(btn)
        }

        configure(seconds: 15, total: 15, lesson: "远眺放松", breakMinutes: 5, nextFocus: 0, snooze: 5, animated: false)
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: glass.frame, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        cardHovered = true
        glass.updateAppearanceColors(highlighted: true, dark: forcedDark)
    }

    override func mouseExited(with event: NSEvent) {
        cardHovered = false
        glass.updateAppearanceColors(highlighted: false, dark: forcedDark)
    }

    @objc private func handleStartNow() { onStartNow?() }
    @objc private func handleSkip() { onSkip?() }
    @objc private func handleSnooze(_ sender: NSButton) {
        let idx = sender.tag
        guard snoozeMinutes.indices.contains(idx) else { return }
        onSnooze?(snoozeMinutes[idx])
    }

    func resetCommitState() {
        dial.setConfirmed(false, animated: false)
        primaryButton.setCommitted(false, animated: false)
        skipButton.setCommitted(false, animated: false)
        snoozeButtons.forEach { $0.setCommitted(false, animated: false) }
        primaryButton.alphaValue = 1
        skipButton.alphaValue = 1
        snoozeButtons.forEach { $0.alphaValue = 1 }
        GlassMotion.resetTransform(on: self)
        cardHovered = false
    }

    /// Shows unmistakable tactile confirmation after clicking +1/+5/+15, Skip, or Start Now before gliding out.
    func applyCommitFeedback(_ feedback: NoticeCommitFeedback, animated: Bool = true) {
        primaryButton.setCommitted(false, animated: false)
        skipButton.setCommitted(false, animated: false)
        snoozeButtons.forEach { $0.setCommitted(false, animated: false) }

        let dimSiblings: (NSButton?) -> Void = { active in
            let targets: [NSButton] = [self.primaryButton, self.skipButton] + self.snoozeButtons
            for btn in targets {
                let targetAlpha: CGFloat = (btn === active) ? 1.0 : (btn === self.skipButton ? 0.24 : 0.44)
                if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.14
                        ctx.timingFunction = GlassMotion.easeOut
                        btn.animator().alphaValue = targetAlpha
                    }
                } else {
                    btn.alphaValue = targetAlpha
                }
            }
        }

        switch feedback {
        case .snooze(let minutes):
            var activeBtn: NSButton?
            if let idx = snoozeMinutes.firstIndex(of: minutes), snoozeButtons.indices.contains(idx) {
                snoozeButtons[idx].setCommitted(true, animated: animated)
                activeBtn = snoozeButtons[idx]
            }
            dimSiblings(activeBtn)
            dial.setConfirmed(true, animated: animated)
            setHeadline("已推迟 \(minutes) 分钟")
            detailLabel.stringValue = "将在 \(minutes) 分钟后再次提醒休息"
            glass.setProgress(1.0, animated: animated)
        case .skip:
            skipButton.setCommitted(true, animated: animated)
            dimSiblings(skipButton)
            dial.setConfirmed(true, animated: animated)
            setHeadline("已跳过本轮")
            detailLabel.stringValue = "已开始新一轮专注计时"
            glass.setProgress(1.0, animated: animated)
        case .startNow:
            primaryButton.setCommitted(true, animated: animated)
            dimSiblings(primaryButton)
            dial.setConfirmed(true, animated: animated)
            glass.setProgress(0, animated: animated)
        }
    }

    private func setHeadline(_ text: String) {
        let dark = forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let color = dark
            ? NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.96)
            : NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.94)
        // Apple Design §15: optical negative tracking for larger tabular numerals
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 21, weight: .semibold),
            .foregroundColor: color,
            .kern: -0.35
        ]
        countdownLabel.attributedStringValue = NSAttributedString(string: text, attributes: attrs)
    }

    func configure(seconds: Int, total: Int, lesson: String, breakMinutes: Int, nextFocus: Int, snooze: Int, animated: Bool, flowWaiting: Bool = false) {
        let safeSec = max(0, seconds)
        let safeTotal = max(1, total)
        let headline = flowWaiting ? "等你停手" : String(format: "%02d:%02d", safeSec / 60, safeSec % 60)
        setHeadline(headline)
        if nextFocus > 0 {
            detailLabel.stringValue = "已达目标 · 下一轮 \(nextFocus) 分钟"
            primaryButton.title = "开始新专注"
            skipButton.isHidden = true
        } else if flowWaiting {
            detailLabel.stringValue = "停手后进入休息 · \(lesson) · \(breakMinutes) 分钟"
            primaryButton.title = "立即休息"
            skipButton.isHidden = false
        } else {
            detailLabel.stringValue = "即将休息 · \(lesson) · \(breakMinutes) 分钟"
            primaryButton.title = "立即休息"
            skipButton.isHidden = false
        }
        let tiers = Self.snoozeTiers(for: snooze)
        snoozeMinutes = tiers
        for (idx, minutes) in tiers.enumerated() {
            snoozeButtons[idx].title = "+\(minutes) 分"
            snoozeButtons[idx].toolTip = "推迟 \(minutes) 分钟后再提醒"
        }
        let frac: CGFloat = flowWaiting ? 0.08 : CGFloat(safeSec) / CGFloat(safeTotal)
        dial.setProgress(frac, animated: animated)
        glass.setProgress(frac, animated: animated)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    func updateColors(dark explicitDark: Bool? = nil) {
        if let explicitDark { forcedDark = explicitDark }
        let dark = forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        setHeadline(countdownLabel.stringValue)
        if dark {
            detailLabel.textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.68)
        } else {
            detailLabel.textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.62)
        }
        glass.updateAppearanceColors(highlighted: cardHovered, dark: dark)
        dial.setDark(dark)
        skipButton.updateStyle(dark: dark)
        primaryButton.updateStyle(dark: dark)
        snoozeButtons.forEach { $0.updateStyle(dark: dark) }
        dial.needsDisplay = true
    }

    func renderForCapture(
        seconds: Int,
        lesson: String,
        breakMinutes: Int = 5,
        snooze: Int = 5,
        dark: Bool,
        commitFeedback: NoticeCommitFeedback? = nil
    ) -> NSBitmapImageRep? {
        appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        resetCommitState()
        configure(seconds: seconds, total: 15, lesson: lesson, breakMinutes: breakMinutes, nextFocus: 0, snooze: snooze, animated: false)
        updateColors(dark: dark)
        if let commitFeedback {
            applyCommitFeedback(commitFeedback, animated: false)
        }
        layoutSubtreeIfNeeded()
        guard let bitmap = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        cacheDisplay(in: bounds, to: bitmap)
        resetCommitState()
        forcedDark = nil
        appearance = nil
        return bitmap
    }
}
