import AppKit
import CoreImage
import ImageIO

struct SceneryCaption: Equatable {
    let title: String
    let region: String
    let intro: String
    let topBright: Bool
    let trScrim: CGFloat
    let blScrim: CGFloat
}

@MainActor
final class RestBackdrop: NSView {
    let countdown = NSTextField(labelWithString: "")
    private let photo = CALayer()
    private let trScrimLayer = CAGradientLayer()
    private let blScrimLayer = CAGradientLayer()
    private let plaqueRule = NSView()
    private let placeLabel = NSTextField(labelWithString: "")
    private let regionLabel = NSTextField(labelWithString: "")
    private let introLabel = NSTextField(wrappingLabelWithString: "")
    private var caption: SceneryCaption?
    private var waiting = false
    private(set) var source: String?
    private(set) var loading: Task<Void, Never>?
    var hasPhoto: Bool { photo.contents != nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerUsesCoreImageFilters = true
        layer?.backgroundColor = NSColor(srgbRed: 16/255, green: 19/255, blue: 25/255, alpha: 1).cgColor

        photo.frame = bounds
        photo.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        photo.contentsGravity = .resizeAspectFill
        photo.masksToBounds = true
        photo.opacity = 1.0
        layer?.addSublayer(photo)

        trScrimLayer.type = .radial
        trScrimLayer.startPoint = CGPoint(x: 0.96, y: 0.96)
        trScrimLayer.endPoint = CGPoint(x: 0.42, y: 0.44)
        layer?.addSublayer(trScrimLayer)

        blScrimLayer.startPoint = CGPoint(x: 0.2, y: 0.0)
        blScrimLayer.endPoint = CGPoint(x: 0.2, y: 0.42)
        layer?.addSublayer(blScrimLayer)

        countdown.font = .monospacedDigitSystemFont(ofSize: 44, weight: .light)
        countdown.textColor = NSColor(srgbRed: 247/255, green: 245/255, blue: 240/255, alpha: 0.96)
        countdown.alignment = .right
        countdown.shadow = makeShadow(opacity: 0.35, radius: 14)
        addSubview(countdown)

        plaqueRule.wantsLayer = true
        plaqueRule.layer?.backgroundColor = NSColor(srgbRed: 247/255, green: 245/255, blue: 240/255, alpha: 0.52).cgColor
        plaqueRule.isHidden = true
        addSubview(plaqueRule)

        placeLabel.font = NSFont(name: "Songti SC", size: 28) ?? .systemFont(ofSize: 26, weight: .medium)
        placeLabel.textColor = NSColor(srgbRed: 250/255, green: 248/255, blue: 244/255, alpha: 0.98)
        placeLabel.shadow = makeShadow(opacity: 0.42, radius: 14)
        placeLabel.isHidden = true
        addSubview(placeLabel)

        regionLabel.font = .systemFont(ofSize: 12, weight: .regular)
        regionLabel.textColor = NSColor(srgbRed: 247/255, green: 245/255, blue: 240/255, alpha: 0.86)
        regionLabel.shadow = makeShadow(opacity: 0.55, radius: 8)
        regionLabel.isHidden = true
        addSubview(regionLabel)

        introLabel.font = .systemFont(ofSize: 13.5, weight: .regular)
        introLabel.textColor = NSColor(srgbRed: 247/255, green: 245/255, blue: 240/255, alpha: 0.90)
        introLabel.maximumNumberOfLines = 2
        introLabel.shadow = makeShadow(opacity: 0.52, radius: 10)
        introLabel.isHidden = true
        addSubview(introLabel)

        updateScrims()
        layoutContent()
    }

    required init?(coder: NSCoder) { nil }

    private func makeShadow(opacity: CGFloat, radius: CGFloat, white: Bool = false) -> NSShadow {
        let shadow = NSShadow()
        shadow.shadowColor = (white ? NSColor.white : NSColor.black).withAlphaComponent(opacity)
        shadow.shadowBlurRadius = radius
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        return shadow
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        photo.frame = bounds
        trScrimLayer.frame = bounds
        blScrimLayer.frame = bounds
        CATransaction.commit()
        layoutContent()
    }

    func setWaiting(_ active: Bool) {
        waiting = active
        if active {
            countdown.font = .systemFont(ofSize: 28, weight: .medium)
            countdown.alignment = .center
            countdown.textColor = NSColor(srgbRed: 250/255, green: 248/255, blue: 244/255, alpha: 0.96)
            countdown.shadow = makeShadow(opacity: 0.55, radius: 18)
        } else {
            applyTopTone()
        }
        layoutContent()
    }

    private func applyTopTone() {
        let bright = !waiting && (caption?.topBright == true)
        countdown.font = .monospacedDigitSystemFont(ofSize: hasPhoto ? 54 : 30, weight: hasPhoto ? .light : .medium)
        countdown.alignment = hasPhoto ? .right : .center
        if bright {
            countdown.textColor = NSColor(srgbRed: 20/255, green: 25/255, blue: 34/255, alpha: 0.94)
            countdown.shadow = makeShadow(opacity: 0.65, radius: 14, white: true)
        } else {
            countdown.textColor = NSColor(srgbRed: 247/255, green: 245/255, blue: 240/255, alpha: 0.96)
            countdown.shadow = makeShadow(opacity: 0.38, radius: 16)
        }
    }

    private func updateScrims() {
        let trAlpha = (!hasPhoto || waiting) ? 0.0 : (caption?.topBright == true ? 0.0 : (caption?.trScrim ?? 0.42))
        let blAlpha = hasPhoto ? (caption?.blScrim ?? 0.54) : 0.0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trScrimLayer.colors = [
            NSColor(srgbRed: 8/255, green: 10/255, blue: 14/255, alpha: trAlpha).cgColor,
            NSColor.clear.cgColor
        ]
        blScrimLayer.colors = [
            NSColor(srgbRed: 8/255, green: 10/255, blue: 14/255, alpha: blAlpha).cgColor,
            NSColor.clear.cgColor
        ]
        CATransaction.commit()
    }

    private func layoutContent() {
        let marginX = min(56.0, max(24.0, bounds.width * 0.04))
        let marginY = min(48.0, max(24.0, bounds.height * 0.045))
        if waiting || !hasPhoto {
            countdown.frame = NSRect(x: marginX, y: bounds.midY - 22, width: max(120, bounds.width - marginX * 2), height: 48)
        } else {
            let w = min(380.0, bounds.width - marginX * 2)
            countdown.frame = NSRect(x: bounds.width - marginX - w, y: bounds.height - marginY - 68, width: w, height: 68)
        }

        let showPlaque = hasPhoto && caption != nil
        plaqueRule.isHidden = !showPlaque
        placeLabel.isHidden = !showPlaque
        regionLabel.isHidden = !showPlaque || (caption?.region.isEmpty ?? true)
        introLabel.isHidden = !showPlaque || (caption?.intro.isEmpty ?? true)
        guard showPlaque else { return }

        let maxW = min(420.0, max(200.0, bounds.width * 0.46))
        introLabel.preferredMaxLayoutWidth = maxW - 18
        let introH = introLabel.isHidden ? 0 : ceil(introLabel.fittingSize.height)
        let regionH: CGFloat = regionLabel.isHidden ? 0 : 18
        let placeH: CGFloat = 36
        var y = marginY
        if !introLabel.isHidden {
            introLabel.frame = NSRect(x: marginX + 16, y: y, width: maxW - 16, height: introH)
            y += introH + 6
        }
        if !regionLabel.isHidden {
            regionLabel.frame = NSRect(x: marginX + 16, y: y, width: maxW - 16, height: regionH)
            y += regionH + 4
        }
        placeLabel.frame = NSRect(x: marginX + 16, y: y, width: maxW - 16, height: placeH)
        let totalH = (y + placeH) - marginY
        plaqueRule.frame = NSRect(x: marginX, y: marginY + 2, width: 1.5, height: max(24, totalH - 4))
    }

    func animateEnter(reducedMotion: Bool, duration: TimeInterval) {
        guard !reducedMotion else { return }
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 1.028
        scale.toValue = 1.0
        scale.duration = duration
        scale.timingFunction = timing
        photo.add(scale, forKey: "enterScale")
    }

    func animateExit(reducedMotion: Bool, duration: TimeInterval) {
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        let overlays: [NSView] = [countdown, plaqueRule, placeLabel, regionLabel, introLabel]
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = reducedMotion ? min(0.18, duration) : min(0.22, duration * 0.5)
            ctx.timingFunction = timing
            for view in overlays where !view.isHidden {
                view.animator().alphaValue = 0
                if !reducedMotion {
                    var f = view.frame
                    f.origin.y -= 4
                    view.animator().frame = f
                }
            }
        }
        guard !reducedMotion else { return }
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 1.0
        scale.toValue = 1.032
        scale.duration = duration
        scale.timingFunction = timing
        scale.fillMode = .forwards
        scale.isRemovedOnCompletion = false
        photo.add(scale, forKey: "exitScale")
        if let blur = CIFilter(name: "CIGaussianBlur") {
            blur.name = "exitBlur"
            blur.setValue(0.0, forKey: kCIInputRadiusKey)
            photo.filters = [blur]
            let blurAnim = CABasicAnimation(keyPath: "filters.exitBlur.inputRadius")
            blurAnim.fromValue = 0.0
            blurAnim.toValue = 8.0
            blurAnim.duration = duration
            blurAnim.timingFunction = timing
            blurAnim.fillMode = .forwards
            blurAnim.isRemovedOnCompletion = false
            photo.add(blurAnim, forKey: "exitBlurRadius")
        }
    }

    func display(_ path: String, caption nextCaption: SceneryCaption? = nil) {
        guard source != path, path.wholeMatch(of: #/scenery/(morning|afternoon|evening|night)-[0-9]{2}\.webp/#) != nil,
              let url = Bundle.main.resourceURL?.appendingPathComponent(path) else { return }
        source = path
        caption = nextCaption
        loading?.cancel()
        loading = Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { () -> CGImage? in
                guard let file = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                return CGImageSourceCreateImageAtIndex(file, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
            }.value
            guard let self, !Task.isCancelled, let image else { return }
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let fade = CATransition()
                fade.duration = 0.72
                fade.type = .fade
                photo.add(fade, forKey: "scenery")
            }
            photo.contents = image
            placeLabel.stringValue = caption?.title ?? ""
            regionLabel.stringValue = caption?.region ?? ""
            introLabel.stringValue = caption?.intro ?? ""
            updateScrims()
            if !waiting { applyTopTone() }
            layoutContent()
        }
    }
}
