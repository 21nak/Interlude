import AppKit

enum NoticePillStyle {
    case primary
    case secondary
    case ghost
}

@MainActor
final class NoticeGlassPillButton: NSButton {
    let pillStyle: NoticePillStyle
    private var tracking: NSTrackingArea?
    private var hovered = false
    private var pressed = false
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
        case .primary:   return .systemFont(ofSize: 12.5, weight: .medium)
        case .secondary: return .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        case .ghost:     return .systemFont(ofSize: 11.5, weight: .medium)
        }
    }

    override var fittingSize: NSSize {
        let s = (labelText as NSString).size(withAttributes: [.font: labelFont])
        let padX: CGFloat = pillStyle == .ghost ? 14 : 20
        return NSSize(width: ceil(s.width) + padX, height: max(24, ceil(s.height) + 10))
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

        switch pillStyle {
        case .primary:
            if dark {
                topColor = NSColor.white.withAlphaComponent(pressed ? 0.16 : hovered ? 0.28 : 0.21)
                botColor = NSColor.white.withAlphaComponent(pressed ? 0.10 : hovered ? 0.18 : 0.12)
                topSheen = hovered ? 0.14 : 0.09
                strokeColor = NSColor.white.withAlphaComponent(hovered ? 0.36 : 0.26)
                textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.96)
            } else {
                topColor = NSColor(srgbRed: 24/255, green: 30/255, blue: 34/255, alpha: pressed ? 0.12 : hovered ? 0.09 : 0.055)
                botColor = NSColor(srgbRed: 24/255, green: 30/255, blue: 34/255, alpha: pressed ? 0.16 : hovered ? 0.13 : 0.095)
                topSheen = 0.34
                strokeColor = NSColor(srgbRed: 24/255, green: 30/255, blue: 34/255, alpha: hovered ? 0.20 : 0.13)
                textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.94)
            }
        case .secondary:
            if dark {
                topColor = NSColor.white.withAlphaComponent(pressed ? 0.14 : hovered ? 0.17 : 0.09)
                botColor = NSColor.white.withAlphaComponent(pressed ? 0.09 : hovered ? 0.11 : 0.045)
                topSheen = hovered ? 0.10 : 0.06
                strokeColor = NSColor.white.withAlphaComponent(hovered ? 0.32 : 0.20)
                textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: hovered ? 0.96 : 0.90)
            } else {
                let a: CGFloat = pressed ? 0.10 : hovered ? 0.07 : 0.025
                topColor = NSColor(srgbRed: 24/255, green: 30/255, blue: 34/255, alpha: a * 0.6)
                botColor = NSColor(srgbRed: 24/255, green: 30/255, blue: 34/255, alpha: a)
                topSheen = 0.24
                strokeColor = NSColor(srgbRed: 24/255, green: 30/255, blue: 34/255, alpha: hovered ? 0.20 : 0.13)
                textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: hovered ? 0.96 : 0.86)
            }
        case .ghost:
            let fillA: CGFloat = dark ? (pressed ? 0.14 : hovered ? 0.10 : 0) : (pressed ? 0.10 : hovered ? 0.065 : 0)
            let base = dark ? NSColor.white : NSColor(srgbRed: 24/255, green: 30/255, blue: 34/255, alpha: 1)
            topColor = base.withAlphaComponent(fillA)
            botColor = base.withAlphaComponent(fillA)
            topSheen = 0
            strokeColor = .clear
            textColor = dark
                ? NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: hovered ? 0.92 : 0.62)
                : NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: hovered ? 0.88 : 0.54)
        }

        // Fill pill with subtle top-to-bottom neutral gradient (NSButton is flipped: y=minY is top)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        if let grad = CGGradient(colorsSpace: cs, colors: [topColor.cgColor, botColor.cgColor] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        }
        if topSheen > 0, let sheen = CGGradient(colorsSpace: cs, colors: [NSColor.white.withAlphaComponent(topSheen).cgColor, NSColor.clear.cgColor] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(sheen, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.48), options: [])
        }
        ctx.restoreGState()

        // Crisp neutral hairline rim
        if strokeColor.alphaComponent > 0 {
            ctx.setStrokeColor(strokeColor.cgColor)
            ctx.setLineWidth(0.85)
            ctx.addPath(path)
            ctx.strokePath()
        }

        // Razor-sharp centered title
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
        hovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        pressed = false
        layer?.setAffineTransform(.identity)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        pressed = true
        needsDisplay = true
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            layer?.setAffineTransform(CGAffineTransform(scaleX: 0.97, y: 0.97))
        }
        super.mouseDown(with: event)
        pressed = false
        layer?.setAffineTransform(.identity)
        needsDisplay = true
    }
}

@MainActor
final class NoticeDialView: NSView {
    private var progress: CGFloat = 1.0
    private var targetProgress: CGFloat = 1.0
    private var link: CADisplayLink?
    private var reducedMotion = false

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError() }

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
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let ink = dark
            ? NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 1)
            : NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 1)

        let cx = bounds.midX
        let cy = bounds.midY
        let outerR = min(bounds.width, bounds.height) / 2 - 1.5

        // Subtle frosted dial base
        ctx.setFillColor(ink.withAlphaComponent(dark ? 0.08 : 0.055).cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - outerR, y: cy - outerR, width: outerR * 2, height: outerR * 2))

        // Delicate 12-hour dial ticks
        ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.22 : 0.18).cgColor)
        ctx.setLineCap(.round)
        for i in 0..<12 {
            let angle = CGFloat(i) * (.pi / 6) - .pi / 2
            let major = i % 3 == 0
            let r0 = outerR - (major ? 4.4 : 3.2)
            let r1 = outerR - 1.5
            ctx.setLineWidth(major ? 1.15 : 0.85)
            ctx.move(to: CGPoint(x: cx + cos(angle) * r0, y: cy + sin(angle) * r0))
            ctx.addLine(to: CGPoint(x: cx + cos(angle) * r1, y: cy + sin(angle) * r1))
            ctx.strokePath()
        }

        // Track ring
        let ringR = outerR - 0.5
        ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.14 : 0.11).cgColor)
        ctx.setLineWidth(2.1)
        ctx.addArc(center: CGPoint(x: cx, y: cy), radius: ringR, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()

        // Active countdown arc (clockwise from 12 o'clock)
        if progress > 0.005 {
            let startAngle = -CGFloat.pi / 2
            let endAngle = startAngle + progress * CGFloat.pi * 2
            ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.90 : 0.86).cgColor)
            ctx.setLineWidth(2.2)
            ctx.setLineCap(.round)
            ctx.addArc(center: CGPoint(x: cx, y: cy), radius: ringR, startAngle: startAngle, endAngle: endAngle, clockwise: false)
            ctx.strokePath()

            // Crisp rotating dial hand synchronized with remaining fraction
            let handLen = outerR - 6.8
            ctx.setStrokeColor(ink.withAlphaComponent(dark ? 0.92 : 0.88).cgColor)
            ctx.setLineWidth(1.65)
            ctx.move(to: CGPoint(x: cx, y: cy))
            ctx.addLine(to: CGPoint(x: cx + cos(endAngle) * handLen, y: cy + sin(endAngle) * handLen))
            ctx.strokePath()
        }

        // Center pivot dot
        ctx.setFillColor(ink.withAlphaComponent(dark ? 0.94 : 0.90).cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - 1.9, y: cy - 1.9, width: 3.8, height: 3.8))
    }
}

@MainActor
final class NoticeCardHostView: NSView {
    static let cardSize = NSSize(width: 364, height: 112)
    static let pad: CGFloat = 10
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

        glass.cornerRadiusValue = 22
        glass.frame = NSRect(x: Self.pad, y: Self.pad, width: Self.cardSize.width, height: Self.cardSize.height)
        addSubview(glass)

        dial.frame = NSRect(x: 16, y: 58, width: 38, height: 38)
        glass.addSubview(dial)

        countdownLabel.font = .monospacedDigitSystemFont(ofSize: 20, weight: .semibold)
        countdownLabel.lineBreakMode = .byTruncatingTail
        countdownLabel.frame = NSRect(x: 66, y: 74, width: 230, height: 24)
        glass.addSubview(countdownLabel)

        detailLabel.font = .systemFont(ofSize: 12.5, weight: .regular)
        detailLabel.lineBreakMode = .byTruncatingTail
        detailLabel.frame = NSRect(x: 66, y: 55, width: 282, height: 17)
        glass.addSubview(detailLabel)

        skipButton.title = "跳过"
        skipButton.toolTip = "跳过本轮休息，直接开始新一轮专注"
        skipButton.frame = NSRect(x: 304, y: 74, width: 44, height: 24)
        skipButton.target = self
        skipButton.action = #selector(handleSkip)
        glass.addSubview(skipButton)

        primaryButton.title = "立即休息"
        primaryButton.frame = NSRect(x: 16, y: 13, width: 104, height: 31)
        primaryButton.target = self
        primaryButton.action = #selector(handleStartNow)
        glass.addSubview(primaryButton)

        for (idx, btn) in snoozeButtons.enumerated() {
            btn.tag = idx
            btn.frame = NSRect(x: 126 + CGFloat(idx) * 76, y: 13, width: 70, height: 31)
            btn.target = self
            btn.action = #selector(handleSnooze(_:))
            glass.addSubview(btn)
        }

        configure(seconds: 15, total: 15, lesson: "远眺放松", breakMinutes: 5, nextFocus: 0, snooze: 5, animated: false)
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func handleStartNow() { onStartNow?() }
    @objc private func handleSkip() { onSkip?() }
    @objc private func handleSnooze(_ sender: NSButton) {
        let idx = sender.tag
        guard snoozeMinutes.indices.contains(idx) else { return }
        onSnooze?(snoozeMinutes[idx])
    }

    func configure(seconds: Int, total: Int, lesson: String, breakMinutes: Int, nextFocus: Int, snooze: Int, animated: Bool, flowWaiting: Bool = false) {
        let safeSec = max(0, seconds)
        let safeTotal = max(1, total)
        countdownLabel.stringValue = flowWaiting ? "等你停手" : String(format: "%02d:%02d", safeSec / 60, safeSec % 60)
        if nextFocus > 0 {
            detailLabel.stringValue = "已达目标 · 下一轮 \(nextFocus) 分钟"
            primaryButton.title = "开始新专注"
            skipButton.isHidden = true
        } else if flowWaiting {
            detailLabel.stringValue = "停手后开始休息 · \(lesson) · \(breakMinutes) 分钟"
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
        dial.setProgress(flowWaiting ? 0.08 : CGFloat(safeSec) / CGFloat(safeTotal), animated: animated)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    func updateColors() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if dark {
            countdownLabel.textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.96)
            detailLabel.textColor = NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.68)
        } else {
            countdownLabel.textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.94)
            detailLabel.textColor = NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.62)
        }
        glass.updateAppearanceColors()
        skipButton.updateStyle(dark: dark)
        primaryButton.updateStyle(dark: dark)
        snoozeButtons.forEach { $0.updateStyle(dark: dark) }
        dial.needsDisplay = true
    }
}
