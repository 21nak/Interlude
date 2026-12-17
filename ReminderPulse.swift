import AppKit

final class ReminderPulse: NSView {
    static let period = 4.0
    private var link: CADisplayLink?
    private var startTime = 0.0
    private var phase = 0.0
    private let trace = CGMutablePath()
    private var samples: [CGPoint] = []
    private let blue = NSColor(srgbRed: 0.21, green: 0.66, blue: 1, alpha: 1)
    private let mint = NSColor(srgbRed: 0.30, green: 1, blue: 0.88, alpha: 1)
    private let violet = NSColor(srgbRed: 0.61, green: 0.49, blue: 1, alpha: 1)

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(false)
        var distance = 0.0
        var last = CGPoint(x: 12, y: 14)
        trace.move(to: last)
        for position in stride(from: 12.0, through: frame.width - 12, by: 0.25) {
            let offset = (position - 12).truncatingRemainder(dividingBy: 106) - 49
            func peak(_ center: Double, _ width: Double) -> Double {
                let delta = (offset - center) / width
                return exp(-delta * delta)
            }
            let height = 2.6 * peak(-19, 4) - 3 * peak(-5, 1.9) + 13 * peak(0, 2.3)
                       - 6 * peak(5, 2.2) + 4.3 * peak(21, 6)
            let point = CGPoint(x: position, y: 14 + height)
            trace.addLine(to: point)
            distance += hypot(point.x - last.x, point.y - last.y)
            while distance >= Double(samples.count) * 0.25 { samples.append(point) }
            last = point
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func start(reducedMotion: Bool) {
        stop()
        setElapsed(reducedMotion ? 2 : 0)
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
        setElapsed(max(0, driver.targetTimestamp - startTime))
    }

    func setElapsed(_ seconds: Double) {
        phase = seconds.truncatingRemainder(dividingBy: Self.period) / Self.period
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let index = Int(phase * Double(samples.count))
        let head = samples[index]
        let tailLength = samples.count / 3
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        let baseline = CGGradient(colorsSpace: space, colors: [blue.withAlphaComponent(0).cgColor,
            blue.withAlphaComponent(0.62).cgColor, mint.withAlphaComponent(0.55).cgColor,
            blue.withAlphaComponent(0.62).cgColor, violet.withAlphaComponent(0).cgColor] as CFArray,
            locations: [0, 0.14, 0.52, 0.86, 1])!
        context.saveGState()
        context.addPath(trace)
        context.setLineWidth(1.15)
        context.setLineJoin(.round)
        context.replacePathWithStrokedPath()
        context.clip()
        context.drawLinearGradient(baseline, start: samples.first!, end: samples.last!, options: [])
        context.restoreGState()

        let trail = CGGradient(colorsSpace: space, colors: [violet.withAlphaComponent(0).cgColor,
            violet.withAlphaComponent(0.7).cgColor, blue.cgColor, mint.cgColor, NSColor.white.cgColor] as CFArray,
            locations: [0, 0.35, 0.62, 0.92, 1])!
        for wrap in [0, samples.count] {
            let first = max(0, index + wrap - tailLength)
            let last = min(samples.count - 1, index + wrap)
            guard last > first else { continue }
            let path = CGMutablePath()
            path.addLines(between: Array(samples[first...last]))
            let end = CGPoint(x: head.x + (wrap == 0 ? 0 : bounds.width - 24), y: 14)
            let start = CGPoint(x: end.x - 106, y: 14)
            for (width, alpha) in [(10.0, 0.06), (5.0, 0.16), (1.7, 1.0)] {
                context.saveGState()
                context.addPath(path)
                context.setLineWidth(width)
                context.setLineJoin(.round)
                context.replacePathWithStrokedPath()
                context.clip()
                context.setAlpha(alpha)
                context.drawLinearGradient(trail, start: start, end: end, options: [])
                context.restoreGState()
            }
        }
        let intensity = min(1, min(phase, 1 - phase) * 22)
        let glow = CGGradient(colorsSpace: space, colors: [mint.withAlphaComponent(0.83 * intensity).cgColor,
            blue.withAlphaComponent(0.29 * intensity).cgColor, blue.withAlphaComponent(0).cgColor] as CFArray,
            locations: [0, 0.36, 1])!
        context.drawRadialGradient(glow, startCenter: head, startRadius: 0, endCenter: head, endRadius: 13, options: [])
        context.setFillColor(NSColor.white.withAlphaComponent(intensity).cgColor)
        context.fillEllipse(in: NSRect(x: head.x - 2.25, y: head.y - 2.25, width: 4.5, height: 4.5))
        let edges = CGGradient(colorsSpace: space, colors: [NSColor.clear.cgColor, NSColor.white.cgColor,
            NSColor.white.cgColor, NSColor.clear.cgColor] as CFArray, locations: [0, 0.06, 0.94, 1])!
        context.setBlendMode(.destinationIn)
        context.drawLinearGradient(edges, start: samples.first!, end: samples.last!, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.endTransparencyLayer()
    }
}
