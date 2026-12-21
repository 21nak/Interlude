import AppKit
import ImageIO

final class RestBackdrop: NSView {
    let countdown = NSTextField(labelWithString: "")
    private let photo = CALayer()
    private(set) var source: String?
    private(set) var loading: Task<Void, Never>?
    var hasPhoto: Bool { photo.contents != nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        photo.frame = bounds
        photo.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        photo.contentsGravity = .resizeAspectFill
        photo.masksToBounds = true
        photo.opacity = 0.55
        layer?.addSublayer(photo)
        countdown.font = .monospacedDigitSystemFont(ofSize: 26, weight: .medium)
        countdown.textColor = .white.withAlphaComponent(0.9)
        countdown.alignment = .center
        countdown.frame = NSRect(x: 0, y: bounds.midY - 18, width: bounds.width, height: 40)
        countdown.autoresizingMask = [.width, .minYMargin, .maxYMargin]
        addSubview(countdown)
    }

    required init?(coder: NSCoder) { nil }

    func display(_ path: String) {
        guard source != path, path.wholeMatch(of: #/scenery/(morning|afternoon|evening|night)-[0-9]{2}\.webp/#) != nil,
              let url = Bundle.main.resourceURL?.appendingPathComponent(path) else { return }
        source = path
        loading?.cancel()
        loading = Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { () -> CGImage? in
                guard let file = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                return CGImageSourceCreateImageAtIndex(file, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
            }.value
            guard let self, !Task.isCancelled, let image else { return }
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let fade = CATransition()
                fade.duration = 0.8
                fade.type = .fade
                photo.add(fade, forKey: "scenery")
            }
            photo.contents = image
        }
    }
}
