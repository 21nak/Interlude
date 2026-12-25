import AppKit
import QuartzCore

// =========================================================================
// Shared Apple Design / Emil Design Eng Motion Helpers (Centered Origin)
// =========================================================================
@MainActor
enum GlassMotion {
    /// Strong Apple/Emil ease-out: immediate tactile velocity, calm settle, zero overshoot
    static let easeOut = CAMediaTimingFunction(controlPoints: 0.23, 1.0, 0.32, 1.0)
    /// Smooth symmetric dismiss ease-out
    static let easeDismiss = CAMediaTimingFunction(controlPoints: 0.25, 1.0, 0.35, 1.0)

    /// Computes a CATransform3D scaled/translated around the view's exact visual center
    /// (fixes AppKit's default (0,0) anchorPoint causing corner-drift when scaling!).
    static func centeredTransform(bounds: NSRect, scale: CGFloat, tx: CGFloat = 0, ty: CGFloat = 0) -> CATransform3D {
        let cx = bounds.midX
        let cy = bounds.midY
        var t = CATransform3DIdentity
        t = CATransform3DTranslate(t, cx + tx, cy + ty, 0)
        t = CATransform3DScale(t, scale, scale, 1)
        t = CATransform3DTranslate(t, -cx, -cy, 0)
        return t
    }

    static func animateTransform(
        on view: NSView,
        scale: CGFloat,
        tx: CGFloat = 0,
        ty: CGFloat = 0,
        duration: CFTimeInterval,
        timing: CAMediaTimingFunction? = nil
    ) {
        let curve = timing ?? easeOut
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let target = centeredTransform(bounds: view.bounds, scale: scale, tx: tx, ty: ty)
        if duration <= 0 || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.removeAnimation(forKey: "glassTransform")
            layer.transform = target
            CATransaction.commit()
            return
        }
        // Apple Design §3 Interruptibility: always start from live presentation value
        let fromValue = layer.presentation()?.transform ?? layer.transform
        let anim = CABasicAnimation(keyPath: "transform")
        anim.fromValue = NSValue(caTransform3D: fromValue)
        anim.toValue = NSValue(caTransform3D: target)
        anim.duration = duration
        anim.timingFunction = curve
        layer.transform = target
        layer.add(anim, forKey: "glassTransform")
    }

    static func animateSpringPop(
        on view: NSView,
        fromScale: CGFloat,
        toScale: CGFloat = 1.0,
        damping: CGFloat = 15,
        stiffness: CGFloat = 340
    ) {
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let target = centeredTransform(bounds: view.bounds, scale: toScale)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.transform = target
            CATransaction.commit()
            return
        }
        let fromValue = centeredTransform(bounds: view.bounds, scale: fromScale)
        let spring = CASpringAnimation(keyPath: "transform")
        spring.fromValue = NSValue(caTransform3D: fromValue)
        spring.toValue = NSValue(caTransform3D: target)
        spring.mass = 1.0
        spring.stiffness = stiffness
        spring.damping = damping
        spring.duration = spring.settlingDuration
        layer.transform = target
        layer.add(spring, forKey: "glassTransform")
    }

    static func resetTransform(on view: NSView) {
        guard let layer = view.layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeAnimation(forKey: "glassTransform")
        layer.transform = CATransform3DIdentity
        CATransaction.commit()
    }
}

enum ReminderGlyphKind: String {
    case water
    case stand
    case eye
    case bell

    static func resolve(kind: String?, text: String) -> ReminderGlyphKind {
        if let kind, let explicit = ReminderGlyphKind(rawValue: kind) { return explicit }
        let lower = text.lowercased()
        if lower.contains("水") || lower.contains("饮") || lower.contains("茶") || lower.contains("咖啡")
            || lower.contains("water") || lower.contains("drink") || lower.contains("cup") {
            return .water
        }
        if lower.contains("站") || lower.contains("起") || lower.contains("走") || lower.contains("伸")
            || lower.contains("腰") || lower.contains("背") || lower.contains("活动")
            || lower.contains("stand") || lower.contains("stretch") || lower.contains("walk") {
            return .stand
        }
        if lower.contains("眼") || lower.contains("眺") || lower.contains("眨") || lower.contains("目")
            || lower.contains("视") || lower.contains("eye") || lower.contains("blink") {
            return .eye
        }
        return .bell
    }
}

/// Unified Apple Liquid Glass surface (continuous squircle, directional specular rim lighting,
/// subtle top glass reflection, and optional whisper-quiet bottom progress trace).
@MainActor
final class ReminderGlassSurface: NSVisualEffectView {
    private let tintLayer = CALayer()
    private let sheenLayer = CAGradientLayer()
    private let rimGradientLayer = CAGradientLayer()
    private let rimMaskLayer = CAShapeLayer()
    private let outerLayer = CAShapeLayer()
    private let progressTrackLayer = CALayer()
    private let progressFillLayer = CALayer()
    private var progressValue: CGFloat? = nil
    private var highlightedState = false
    private var confirmedState = false
    private var forcedDark: Bool?
    var cornerRadiusValue: CGFloat = 29

    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerCurve = .continuous

        tintLayer.cornerCurve = .continuous
        layer?.addSublayer(tintLayer)

        sheenLayer.cornerCurve = .continuous
        sheenLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        sheenLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        layer?.addSublayer(sheenLayer)

        // Directional optical rim: bright top specular edge tapering gently along sides & bottom
        rimGradientLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        rimGradientLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        rimMaskLayer.fillColor = nil
        rimMaskLayer.strokeColor = NSColor.white.cgColor
        rimMaskLayer.lineWidth = 1.05
        rimGradientLayer.mask = rimMaskLayer
        layer?.addSublayer(rimGradientLayer)

        outerLayer.fillColor = nil
        outerLayer.lineWidth = 0.75
        layer?.addSublayer(outerLayer)

        progressTrackLayer.isHidden = true
        progressFillLayer.isHidden = true
        progressTrackLayer.cornerRadius = 0.75
        progressFillLayer.cornerRadius = 0.75
        layer?.addSublayer(progressTrackLayer)
        layer?.addSublayer(progressFillLayer)

        updateAppearanceColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    var isDarkMode: Bool {
        forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
    }

    private static func roundedMask(size: NSSize, radius: CGFloat) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
    }

    func setProgress(_ value: CGFloat?, animated: Bool = false) {
        progressValue = value.map { max(0, min(1, $0)) }
        layoutProgress(animated: animated)
    }

    private func layoutProgress(animated: Bool) {
        guard let value = progressValue, bounds.width > 40 else {
            progressTrackLayer.isHidden = true
            progressFillLayer.isHidden = true
            return
        }
        let radius = min(cornerRadiusValue, min(bounds.width, bounds.height) / 2)
        let insetX = max(24, radius * 0.94)
        let trackW = max(12, bounds.width - insetX * 2)
        let trackRect = CGRect(x: insetX, y: 2.8, width: trackW, height: 1.7)
        let fillRect = CGRect(x: insetX, y: 2.8, width: max(0, trackW * value), height: 1.7)
        CATransaction.begin()
        CATransaction.setDisableActions(!animated || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        if animated {
            CATransaction.setAnimationDuration(0.24)
            CATransaction.setAnimationTimingFunction(GlassMotion.easeOut)
        }
        progressTrackLayer.isHidden = false
        progressFillLayer.isHidden = false
        progressTrackLayer.frame = trackRect
        progressFillLayer.frame = fillRect
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        guard bounds.width > 1, bounds.height > 1 else { return }
        let radius = min(cornerRadiusValue, min(bounds.width, bounds.height) / 2)
        maskImage = Self.roundedMask(size: bounds.size, radius: radius)
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        tintLayer.frame = bounds
        tintLayer.cornerRadius = radius
        sheenLayer.frame = bounds
        sheenLayer.cornerRadius = radius
        rimGradientLayer.frame = bounds
        rimMaskLayer.frame = bounds
        outerLayer.frame = bounds
        rimMaskLayer.path = CGPath(roundedRect: bounds.insetBy(dx: 0.9, dy: 0.9), cornerWidth: max(0, radius - 0.9), cornerHeight: max(0, radius - 0.9), transform: nil)
        outerLayer.path = CGPath(roundedRect: bounds.insetBy(dx: 0.375, dy: 0.375), cornerWidth: max(0, radius - 0.375), cornerHeight: max(0, radius - 0.375), transform: nil)
        layoutProgress(animated: false)
        updateAppearanceColors(highlighted: highlightedState, confirmed: confirmedState, dark: forcedDark)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearanceColors(highlighted: highlightedState, confirmed: confirmedState, dark: forcedDark)
    }

    func updateAppearanceColors(highlighted: Bool = false, confirmed: Bool = false, dark explicitDark: Bool? = nil) {
        highlightedState = highlighted
        confirmedState = confirmed
        if let explicitDark { forcedDark = explicitDark }
        let dark = isDarkMode
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if dark {
            material = .hudWindow
            if confirmed {
                // Crisp high-contrast luminous polarity inversion on confirm (neutral alabaster glass)
                tintLayer.backgroundColor = NSColor(srgbRed: 248/255, green: 248/255, blue: 245/255, alpha: 0.94).cgColor
                sheenLayer.colors = [
                    NSColor.white.withAlphaComponent(0.60).cgColor,
                    NSColor.white.withAlphaComponent(0.10).cgColor,
                    NSColor.clear.cgColor
                ]
                sheenLayer.locations = [0, 0.45, 1]
                rimGradientLayer.colors = [
                    NSColor.white.withAlphaComponent(0.98).cgColor,
                    NSColor.white.withAlphaComponent(0.65).cgColor,
                    NSColor.white.withAlphaComponent(0.45).cgColor
                ]
                rimGradientLayer.locations = [0, 0.45, 1]
                outerLayer.strokeColor = NSColor.black.withAlphaComponent(0.32).cgColor
            } else {
                let alpha: CGFloat = highlighted ? 0.50 : 0.58
                tintLayer.backgroundColor = NSColor(srgbRed: 16/255, green: 18/255, blue: 23/255, alpha: alpha).cgColor
                sheenLayer.colors = [
                    NSColor.white.withAlphaComponent(highlighted ? 0.25 : 0.17).cgColor,
                    NSColor.white.withAlphaComponent(highlighted ? 0.05 : 0.025).cgColor,
                    NSColor.clear.cgColor
                ]
                sheenLayer.locations = [0, 0.46, 1]
                rimGradientLayer.colors = [
                    NSColor.white.withAlphaComponent(highlighted ? 0.52 : 0.40).cgColor,
                    NSColor.white.withAlphaComponent(highlighted ? 0.24 : 0.18).cgColor,
                    NSColor.white.withAlphaComponent(highlighted ? 0.16 : 0.11).cgColor
                ]
                rimGradientLayer.locations = [0, 0.48, 1]
                outerLayer.strokeColor = NSColor.black.withAlphaComponent(0.48).cgColor
            }
            progressTrackLayer.backgroundColor = NSColor.white.withAlphaComponent(0.10).cgColor
            progressFillLayer.backgroundColor = NSColor.white.withAlphaComponent(highlighted ? 0.52 : 0.36).cgColor
        } else {
            material = .popover
            if confirmed {
                // Crisp high-contrast polarity inversion on confirm (deep obsidian glass)
                tintLayer.backgroundColor = NSColor(srgbRed: 22/255, green: 24/255, blue: 29/255, alpha: 0.92).cgColor
                sheenLayer.colors = [
                    NSColor.white.withAlphaComponent(0.24).cgColor,
                    NSColor.white.withAlphaComponent(0.04).cgColor,
                    NSColor.clear.cgColor
                ]
                sheenLayer.locations = [0, 0.45, 1]
                rimGradientLayer.colors = [
                    NSColor.white.withAlphaComponent(0.42).cgColor,
                    NSColor.white.withAlphaComponent(0.18).cgColor,
                    NSColor.white.withAlphaComponent(0.12).cgColor
                ]
                rimGradientLayer.locations = [0, 0.45, 1]
                outerLayer.strokeColor = NSColor.black.withAlphaComponent(0.32).cgColor
            } else {
                let alpha: CGFloat = highlighted ? 0.80 : 0.72
                tintLayer.backgroundColor = NSColor(srgbRed: 253/255, green: 253/255, blue: 255/255, alpha: alpha).cgColor
                sheenLayer.colors = [
                    NSColor.white.withAlphaComponent(highlighted ? 0.86 : 0.76).cgColor,
                    NSColor.white.withAlphaComponent(0.14).cgColor,
                    NSColor.clear.cgColor
                ]
                sheenLayer.locations = [0, 0.48, 1]
                rimGradientLayer.colors = [
                    NSColor.white.withAlphaComponent(0.98).cgColor,
                    NSColor.white.withAlphaComponent(0.68).cgColor,
                    NSColor.white.withAlphaComponent(0.52).cgColor
                ]
                rimGradientLayer.locations = [0, 0.5, 1]
                outerLayer.strokeColor = NSColor(srgbRed: 18/255, green: 22/255, blue: 28/255, alpha: highlighted ? 0.16 : 0.11).cgColor
            }
            progressTrackLayer.backgroundColor = NSColor(srgbRed: 18/255, green: 22/255, blue: 28/255, alpha: 0.08).cgColor
            progressFillLayer.backgroundColor = NSColor(srgbRed: 18/255, green: 22/255, blue: 28/255, alpha: highlighted ? 0.42 : 0.28).cgColor
        }
        CATransaction.commit()
    }
}

/// Subtle frosted circular icon well behind the animated water/stand/eye glyph.
@MainActor
final class ReminderIconWell: NSView {
    private var forcedDark: Bool?
    private var highlighted = false

    func update(dark: Bool? = nil, highlighted: Bool = false) {
        if let dark { forcedDark = dark }
        self.highlighted = highlighted
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dark = forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let rect = bounds.insetBy(dx: 0.75, dy: 0.75)
        let fill = dark
            ? NSColor.white.withAlphaComponent(highlighted ? 0.11 : 0.075)
            : NSColor(srgbRed: 20/255, green: 24/255, blue: 30/255, alpha: highlighted ? 0.065 : 0.045)
        let stroke = dark
            ? NSColor.white.withAlphaComponent(highlighted ? 0.20 : 0.13)
            : NSColor(srgbRed: 20/255, green: 24/255, blue: 30/255, alpha: highlighted ? 0.12 : 0.08)
        ctx.setFillColor(fill.cgColor)
        ctx.fillEllipse(in: rect)
        ctx.setStrokeColor(stroke.cgColor)
        ctx.setLineWidth(0.75)
        ctx.strokeEllipse(in: rect)
    }
}

@MainActor
private final class ReminderCheckGlyphView: NSView {
    var inverted = false
    var forcedDark: Bool?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dark = forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let useDarkInk = inverted ? dark : !dark
        let ink = useDarkInk
            ? NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.94)
            : NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.96)
        let cx = bounds.midX
        let cy = bounds.midY
        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineWidth(inverted ? 2.3 : 2.05)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.move(to: CGPoint(x: cx - 5.2, y: cy + 0.1))
        ctx.addLine(to: CGPoint(x: cx - 1.5, y: cy - 3.6))
        ctx.addLine(to: CGPoint(x: cx + 5.4, y: cy + 3.6))
        ctx.strokePath()
    }
}

@MainActor
final class ReminderCheckOrb: NSButton {
    let glass = ReminderGlassSurface(frame: .zero)
    private let markView = ReminderCheckGlyphView(frame: .zero)
    private let rippleLayer = CAShapeLayer()
    private var tracking: NSTrackingArea?
    private var hovered = false
    private(set) var isConfirmed = false
    private var forcedDark: Bool?

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        title = ""
        wantsLayer = true
        layer?.masksToBounds = false
        setAccessibilityLabel("知道了")
        toolTip = "知道了"

        rippleLayer.fillColor = nil
        rippleLayer.lineWidth = 1.5
        rippleLayer.opacity = 0
        layer?.addSublayer(rippleLayer)

        glass.cornerRadiusValue = 23
        glass.autoresizingMask = [.width, .height]
        addSubview(glass)

        markView.autoresizingMask = [.width, .height]
        addSubview(markView)
    }

    required init?(coder: NSCoder) { fatalError() }

    private var isDarkMode: Bool {
        forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
    }

    override func layout() {
        super.layout()
        glass.frame = bounds
        glass.cornerRadiusValue = min(bounds.width, bounds.height) / 2
        glass.layoutSubtreeIfNeeded()
        markView.frame = bounds
        rippleLayer.frame = bounds
        rippleLayer.path = CGPath(ellipseIn: bounds.insetBy(dx: 1, dy: 1), transform: nil)
        updateInk()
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
        updateInk()
    }

    func resetState() {
        isConfirmed = false
        hovered = false
        markView.inverted = false
        rippleLayer.removeAllAnimations()
        rippleLayer.opacity = 0
        GlassMotion.resetTransform(on: self)
        updateInk()
    }

    /// Plays the Apple Design confirm-commit beat: high-contrast polarity flip + centered spring pop + concentric glass ring.
    func triggerConfirmFeedback(dark explicitDark: Bool? = nil) {
        if let explicitDark { forcedDark = explicitDark }
        isConfirmed = true
        markView.inverted = true
        updateInk(dark: forcedDark)

        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        GlassMotion.animateSpringPop(on: self, fromScale: 0.90, toScale: 1.0, damping: 14, stiffness: 360)

        let dark = isDarkMode
        rippleLayer.removeAllAnimations()
        rippleLayer.strokeColor = (dark ? NSColor.white : NSColor(srgbRed: 22/255, green: 24/255, blue: 29/255, alpha: 1))
            .withAlphaComponent(dark ? 0.55 : 0.34).cgColor
        let fromT = GlassMotion.centeredTransform(bounds: bounds, scale: 1.0)
        let toT = GlassMotion.centeredTransform(bounds: bounds, scale: 1.44)
        let scaleAnim = CABasicAnimation(keyPath: "transform")
        scaleAnim.fromValue = NSValue(caTransform3D: fromT)
        scaleAnim.toValue = NSValue(caTransform3D: toT)
        let fadeAnim = CABasicAnimation(keyPath: "opacity")
        fadeAnim.fromValue = 0.62
        fadeAnim.toValue = 0.0
        let group = CAAnimationGroup()
        group.animations = [scaleAnim, fadeAnim]
        group.duration = 0.30
        group.timingFunction = GlassMotion.easeOut
        rippleLayer.opacity = 0
        rippleLayer.add(group, forKey: "confirmRipple")
    }

    func updateInk(dark explicitDark: Bool? = nil) {
        if let explicitDark { forcedDark = explicitDark }
        markView.forcedDark = forcedDark
        glass.updateAppearanceColors(highlighted: hovered, confirmed: isConfirmed, dark: forcedDark)
        markView.needsDisplay = true
    }

    override func mouseEntered(with event: NSEvent) {
        guard !isConfirmed else { return }
        hovered = true
        updateInk()
        GlassMotion.animateTransform(on: self, scale: 1.06, duration: 0.16)
    }

    override func mouseExited(with event: NSEvent) {
        guard !isConfirmed else { return }
        hovered = false
        updateInk()
        GlassMotion.animateTransform(on: self, scale: 1.0, duration: 0.16)
    }

    override func mouseDown(with event: NSEvent) {
        guard !isConfirmed else { return }
        GlassMotion.animateTransform(on: self, scale: 0.90, duration: 0.09)
        super.mouseDown(with: event)
        if !isConfirmed {
            GlassMotion.animateTransform(on: self, scale: hovered ? 1.06 : 1.0, duration: 0.14)
        }
    }
}

@MainActor
final class ReminderHostView: NSView {
    var onHoverChanged: ((Bool) -> Void)?
    var onAppearanceChanged: (() -> Void)?
    private var tracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { onHoverChanged?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChanged?(false) }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onAppearanceChanged?()
    }
}

@MainActor
final class ReminderPulse: NSView {
    static let period = 3.6
    private static let activeDuration = 2.85
    private var link: CADisplayLink?
    private var startTime = 0.0
    private(set) var elapsed = 0.0
    private(set) var kind: ReminderGlyphKind = .water
    private var reducedMotion = false
    var forcedDark: Bool?

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError() }

    func start(kind: ReminderGlyphKind = .water, reducedMotion: Bool) {
        stop()
        self.kind = kind
        self.reducedMotion = reducedMotion
        setElapsed(reducedMotion ? Self.activeDuration : 0)
        guard !reducedMotion else { return }
        startTime = CACurrentMediaTime()
        let driver = displayLink(target: self, selector: #selector(step))
        driver.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        driver.add(to: .main, forMode: .common)
        link = driver
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ driver: CADisplayLink) {
        let dt = max(0, driver.targetTimestamp - startTime)
        setElapsed(dt)
        if dt >= Self.activeDuration { stop() }
    }

    func setElapsed(_ seconds: Double) {
        elapsed = max(0, seconds)
        needsDisplay = true
    }

    private static func clamp01(_ v: Double) -> Double { max(0, min(1, v)) }
    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
    private static func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let t = clamp01((x - e0) / (e1 - e0))
        return t * t * (3 - 2 * t)
    }
    private static func easeInOutCubic(_ t: Double) -> Double {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let dark = forcedDark ?? (effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let ink = dark
            ? NSColor(srgbRed: 250/255, green: 249/255, blue: 246/255, alpha: 0.96)
            : NSColor(srgbRed: 18/255, green: 20/255, blue: 24/255, alpha: 0.94)

        ctx.saveGState()
        ctx.scaleBy(x: bounds.width / 28.0, y: bounds.height / 28.0)
        let ms = elapsed * 1000.0
        switch kind {
        case .water: drawWater(ctx, ms: ms, ink: ink)
        case .stand: drawStand(ctx, ms: ms, ink: ink)
        case .eye:   drawEye(ctx, ms: ms, ink: ink)
        case .bell:  drawBell(ctx, ms: ms, ink: ink)
        }
        ctx.restoreGState()
    }

    private func dropletPath() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 14.0, y: 2.6))
        p.addCurve(to: CGPoint(x: 21.8, y: 17.0), control1: CGPoint(x: 14.6, y: 4.2), control2: CGPoint(x: 21.8, y: 11.6))
        p.addArc(center: CGPoint(x: 14.0, y: 17.0), radius: 7.8, startAngle: 0, endAngle: .pi, clockwise: false)
        p.addCurve(to: CGPoint(x: 14.0, y: 2.6), control1: CGPoint(x: 6.2, y: 11.6), control2: CGPoint(x: 13.4, y: 4.2))
        p.closeSubpath()
        return p
    }

    private func drawWater(_ ctx: CGContext, ms: Double, ink: NSColor) {
        let yEmpty = 23.6
        let yCalm = 13.0
        var y = yCalm
        var env = 0.0
        var phase = 0.0

        if !reducedMotion {
            let t = max(0, ms - 380.0)
            let u = Self.clamp01(t / 1260.0)
            let rise = 1.0 - pow(1.0 - u, 2.35)
            y = Self.lerp(yEmpty, yCalm, rise)
            let damp = t <= 1180.0 ? 1.0 : exp(-3.4 * ((t - 1180.0) / 1000.0))
            env = Self.smoothstep(0, 200, t) * damp * (1.0 - Self.smoothstep(2080, 2320, t))
            phase = (t / 1000.0) * Double.pi * 3.85
        }

        let tilt = sin(phase) * 2.65 * env
        let crest = cos(phase * 1.32 + 0.55) * 1.65 * env
        let yL = y + tilt
        let yM = y - crest * 0.48
        let yR = y - tilt

        let drop = dropletPath()
        ctx.saveGState()
        ctx.addPath(drop)
        ctx.clip()

        let bTilt = -sin(phase + 0.85) * 2.15 * env
        let bCrest = sin(phase * 1.25) * 1.2 * env
        let by = y - 0.75 * env
        let byL = by + bTilt
        let byM = by + bCrest * 0.4
        let byR = by - bTilt
        let back = CGMutablePath()
        back.move(to: CGPoint(x: 4, y: byL))
        back.addCurve(to: CGPoint(x: 14, y: byM), control1: CGPoint(x: 9, y: byL + bCrest), control2: CGPoint(x: 11.5, y: byM - bCrest * 0.5))
        back.addCurve(to: CGPoint(x: 24, y: byR), control1: CGPoint(x: 16.5, y: byM + bCrest * 0.5), control2: CGPoint(x: 19, y: byR - bCrest))
        back.addLine(to: CGPoint(x: 24, y: 27.5))
        back.addLine(to: CGPoint(x: 4, y: 27.5))
        back.closeSubpath()
        ctx.setFillColor(ink.withAlphaComponent(0.14 + 0.24 * env).cgColor)
        ctx.addPath(back)
        ctx.fillPath()

        let wave = CGMutablePath()
        wave.move(to: CGPoint(x: 4, y: yL))
        wave.addCurve(to: CGPoint(x: 14, y: yM), control1: CGPoint(x: 8.4, y: yL - crest * 1.15), control2: CGPoint(x: 11.2, y: yM + crest * 0.65))
        wave.addCurve(to: CGPoint(x: 24, y: yR), control1: CGPoint(x: 16.8, y: yM - crest * 0.65), control2: CGPoint(x: 19.6, y: yR + crest * 1.15))
        let fill = wave.mutableCopy()!
        fill.addLine(to: CGPoint(x: 24, y: 27.5))
        fill.addLine(to: CGPoint(x: 4, y: 27.5))
        fill.closeSubpath()
        ctx.setFillColor(ink.withAlphaComponent(0.90).cgColor)
        ctx.addPath(fill)
        ctx.fillPath()

        ctx.setStrokeColor(ink.withAlphaComponent(0.95).cgColor)
        ctx.setLineWidth(1.15)
        ctx.setLineCap(.round)
        ctx.addPath(wave)
        ctx.strokePath()
        ctx.restoreGState()

        ctx.setStrokeColor(ink.withAlphaComponent(0.94).cgColor)
        ctx.setLineWidth(1.75)
        ctx.setLineJoin(.round)
        ctx.addPath(drop)
        ctx.strokePath()
    }

    private func drawStand(_ ctx: CGContext, ms: Double, ink: NSColor) {
        var standP = 1.0
        var raiseP = 1.0
        var raiseFore = 1.0
        var lowerP = 1.0
        var lowerFore = 1.0
        var apexBreath = 0.0

        if !reducedMotion {
            let t = max(0, ms - 380.0)
            standP = Self.easeInOutCubic(Self.clamp01(t / 700.0))
            raiseP = Self.easeInOutCubic(Self.clamp01((t - 520.0) / 760.0))
            raiseFore = Self.easeInOutCubic(Self.clamp01((t - 600.0) / 780.0))
            lowerP = Self.easeInOutCubic(Self.clamp01((t - 1460.0) / 680.0))
            lowerFore = Self.easeInOutCubic(Self.clamp01((t - 1530.0) / 700.0))
            apexBreath = sin(Self.clamp01((t - 1200.0) / 380.0) * Double.pi)
        }

        let cx = 14.0
        let footY = 24.8
        let stretchLift = raiseP * (1.0 - lowerP)

        let footDx = Self.lerp(2.85, 2.35, standP)
        let hipY = Self.lerp(19.75, 16.50, standP) - stretchLift * 0.35 - apexBreath * 0.16
        let hipDx = Self.lerp(1.58, 1.48, standP)
        let kneeDx = Self.lerp(3.85, 2.02, standP)
        let kneeY = Self.lerp(21.35, 20.65, standP)

        let torsoH = Self.lerp(5.15, 6.20, standP) + stretchLift * 0.48 + apexBreath * 0.18
        let shY = hipY - torsoH
        let shDx = Self.lerp(2.55, 2.65, standP)
        let waistDx = Self.lerp(1.92, 1.88, standP)
        let midY = shY + torsoH * 0.56
        let headY = shY - Self.lerp(3.40, 3.68, standP)

        let baseT1 = Self.lerp(46, 22, standP)
        let baseT2 = Self.lerp(24, 8, standP)
        var t1 = Self.lerp(baseT1, 145, raiseP)
        var t2 = Self.lerp(baseT2, 192, raiseFore)
        t1 = Self.lerp(t1, 18, lowerP)
        t2 = Self.lerp(t2, 6, lowerFore)

        let rad1 = t1 * Double.pi / 180.0
        let rad2 = t2 * Double.pi / 180.0
        let rShX = cx + shDx
        let rElbX = rShX + 3.85 * sin(rad1)
        let rElbY = shY + 3.85 * cos(rad1)
        let rWriX = rElbX + 3.75 * sin(rad2)
        let rWriY = rElbY + 3.75 * cos(rad2)
        let mir: (Double) -> Double = { 2 * cx - $0 }

        ctx.setFillColor(ink.cgColor)
        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        ctx.fillEllipse(in: CGRect(x: cx - 2.25, y: headY - 2.25, width: 4.5, height: 4.5))

        let torso = CGMutablePath()
        torso.move(to: CGPoint(x: mir(rShX), y: shY))
        torso.addLine(to: CGPoint(x: rShX, y: shY))
        torso.addQuadCurve(to: CGPoint(x: cx + hipDx, y: hipY), control: CGPoint(x: cx + waistDx, y: midY))
        torso.addLine(to: CGPoint(x: cx - hipDx, y: hipY))
        torso.addQuadCurve(to: CGPoint(x: mir(rShX), y: shY), control: CGPoint(x: cx - waistDx, y: midY))
        torso.closeSubpath()
        ctx.addPath(torso)
        ctx.fillPath()
        ctx.setLineWidth(1.25)
        ctx.addPath(torso)
        ctx.strokePath()

        ctx.setLineWidth(2.05)
        for sign in [-1.0, 1.0] {
            let leg = CGMutablePath()
            leg.move(to: CGPoint(x: cx + sign * hipDx, y: hipY))
            leg.addLine(to: CGPoint(x: cx + sign * kneeDx, y: kneeY))
            leg.addLine(to: CGPoint(x: cx + sign * footDx, y: footY))
            ctx.addPath(leg)
            ctx.strokePath()
        }

        ctx.setLineWidth(1.9)
        let armR = CGMutablePath()
        armR.move(to: CGPoint(x: rShX, y: shY))
        armR.addLine(to: CGPoint(x: rElbX, y: rElbY))
        armR.addLine(to: CGPoint(x: rWriX, y: rWriY))
        ctx.addPath(armR)
        ctx.strokePath()

        let armL = CGMutablePath()
        armL.move(to: CGPoint(x: mir(rShX), y: shY))
        armL.addLine(to: CGPoint(x: mir(rElbX), y: rElbY))
        armL.addLine(to: CGPoint(x: mir(rWriX), y: rWriY))
        ctx.addPath(armL)
        ctx.strokePath()
    }

    private func drawEye(_ ctx: CGContext, ms: Double, ink: NSColor) {
        ctx.saveGState()
        let scale = 26.0 / 24.0
        ctx.translateBy(x: 1.0, y: 1.0)
        ctx.scaleBy(x: scale, y: scale)

        let b1 = reducedMotion ? 0.0 : sin(Self.clamp01((ms - 420.0) / 560.0) * Double.pi)
        let b2 = reducedMotion ? 0.0 : sin(Self.clamp01((ms - 1650.0) / 480.0) * Double.pi) * 0.85
        let blink = max(b1, b2)
        let topY = 5.0 + 8.6 * blink
        let botY = 19.0 - 5.4 * blink

        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(1.65)
        let top = CGMutablePath()
        top.move(to: CGPoint(x: 2.6, y: 12))
        top.addQuadCurve(to: CGPoint(x: 21.4, y: 12), control: CGPoint(x: 12, y: topY))
        ctx.addPath(top)
        ctx.strokePath()

        ctx.setStrokeColor(ink.withAlphaComponent(0.82).cgColor)
        ctx.setLineWidth(1.55)
        let bot = CGMutablePath()
        bot.move(to: CGPoint(x: 2.6, y: 12))
        bot.addQuadCurve(to: CGPoint(x: 21.4, y: 12), control: CGPoint(x: 12, y: botY))
        ctx.addPath(bot)
        ctx.strokePath()

        let r = 2.7 * max(0.0, 1.0 - blink * 1.35)
        if r > 0.1 {
            ctx.setFillColor(ink.cgColor)
            ctx.fillEllipse(in: CGRect(x: 12 - r, y: 12 - r, width: r * 2, height: r * 2))
        }
        ctx.restoreGState()
    }

    private func drawBell(_ ctx: CGContext, ms: Double, ink: NSColor) {
        var angle = 0.0
        if !reducedMotion {
            let t = max(0, ms - 380.0) / 1000.0
            let env = Self.smoothstep(0, 0.12, t) * exp(-3.0 * t) * (1.0 - Self.smoothstep(1.55, 1.85, t))
            angle = sin(t * Double.pi * 4.4) * 0.24 * env
        }
        ctx.saveGState()
        ctx.translateBy(x: 14, y: 5.5)
        ctx.rotate(by: angle)
        ctx.translateBy(x: -14, y: -5.5)

        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineWidth(1.75)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let body = CGMutablePath()
        body.move(to: CGPoint(x: 6.2, y: 19.6))
        body.addLine(to: CGPoint(x: 21.8, y: 19.6))
        body.addLine(to: CGPoint(x: 19.8, y: 15.6))
        body.addLine(to: CGPoint(x: 19.8, y: 11.4))
        body.addArc(center: CGPoint(x: 14, y: 11.4), radius: 5.8, startAngle: 0, endAngle: .pi, clockwise: true)
        body.addLine(to: CGPoint(x: 8.2, y: 15.6))
        body.closeSubpath()
        ctx.addPath(body)
        ctx.strokePath()

        let clapper = CGMutablePath()
        clapper.move(to: CGPoint(x: 11.7, y: 22.3))
        clapper.addQuadCurve(to: CGPoint(x: 16.3, y: 22.3), control: CGPoint(x: 14, y: 24.4))
        ctx.addPath(clapper)
        ctx.strokePath()
        ctx.restoreGState()
    }
}
