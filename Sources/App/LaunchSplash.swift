import AppKit
import CoreText
import QuartzCore

/// Renders the same launch composition at window, Retina, and video sizes.
final class LaunchSplashScene {
    static let duration: TimeInterval = 4
    static let frameRate = 30

    private struct Particle {
        let origin: CGPoint
        let control: CGPoint
        let target: CGPoint
        let delay: CGFloat
        let duration: CGFloat
        let radius: CGFloat
        let brightness: CGFloat
        let color: CGColor
    }

    private let center = CGPoint(x: 480, y: 293)
    private let gradients: (glow: CGGradient, icon: CGGradient)
    private let noise: CGImage?
    private let particles: [Particle]
    private let wordmark: CTLine
    private let icon: CGImage?
    private let glyph: [CGRect]

    init(icon: NSImage?) {
        var iconRect = CGRect(x: 0, y: 0, width: 512, height: 512)
        self.icon = icon?.cgImage(forProposedRect: &iconRect, context: nil, hints: nil)
        gradients = (
            Self.gradient([0x8c79bf, 0x63579d, 0x201631], alpha: [0.26, 0.07, 0], stops: [0, 0.42, 1]),
            Self.gradient([0x3a3258, 0x1a2444], stops: [0, 1])
        )
        noise = Self.makeNoise()
        wordmark = CTLineCreateWithAttributedString(NSAttributedString(string: "MakeTools", attributes: [
            .font: NSFont.systemFont(ofSize: 34, weight: .medium),
            .kern: 1.4,
            .foregroundColor: NSColor(cgColor: Self.color(0xe9e4f6)) ?? .white
        ]))

        let tiles = [(x: -44.0, y: 4.0), (x: 4.0, y: 4.0), (x: -44.0, y: -44.0), (x: 4.0, y: -44.0)]
            .map { CGRect(x: 480 + $0.x, y: 293 + $0.y, width: 40, height: 40) }
        glyph = tiles
        let palette = [Self.color(0xb7a8e0), Self.color(0xa6bbe7), Self.color(0xe0d6f6), Self.color(0x8079bc)]
        var random = LaunchRandom(seed: 492_815)
        particles = (0..<228).map { index in
            let tile = tiles[index % tiles.count]
            let position = random.next()
            let edge = random.next() * 68
            let origin: CGPoint
            switch index % 4 {
            case 0: origin = CGPoint(x: edge - 19, y: position * 540)
            case 1: origin = CGPoint(x: 979 - edge, y: position * 540)
            case 2: origin = CGPoint(x: position * 960, y: edge - 19)
            default: origin = CGPoint(x: position * 960, y: 559 - edge)
            }
            let target = CGPoint(x: tile.minX + random.next() * tile.width, y: tile.minY + random.next() * tile.height)
            let twist = (random.next() - 0.5) * 280
            let control = CGPoint(x: (origin.x + target.x) * 0.5 + twist, y: (origin.y + target.y) * 0.5 - twist * 0.64)
            return Particle(origin: origin, control: control, target: target, delay: random.next() * 0.73,
                            duration: 0.98 + random.next() * 0.76, radius: 0.55 + random.next() * 1.45,
                            brightness: 0.32 + random.next() * 0.68, color: palette[index % palette.count])
        }
    }

    func draw(in context: CGContext, bounds: CGRect, elapsed: TimeInterval) {
        let time = CGFloat(max(0, min(elapsed, Self.duration)))
        let scale = min(bounds.width / 960, bounds.height / 540)
        guard scale > 0 else { return }

        context.saveGState()
        context.clip(to: bounds)
        context.clear(bounds)
        context.translateBy(x: bounds.midX - 480 * scale, y: bounds.midY - 270 * scale)
        context.scaleBy(x: scale, y: scale)
        context.setAlpha(Self.ease(0, 0.66, time))
        context.drawRadialGradient(gradients.glow, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: 162, options: [])
        context.setAlpha(1)
        drawParticles(context, time: time)
        drawMark(context, time: time)
        drawWordmark(context, time: time)
        context.restoreGState()
    }

    private func drawParticles(_ context: CGContext, time: CGFloat) {
        for particle in particles {
            let progress = min(1, max(0, (time - particle.delay) / particle.duration))
            let opacity = Self.ease(0, 0.13, progress) * (1 - Self.ease(0.78, 1, progress)) * particle.brightness
            guard opacity > 0.01 else { continue }
            let motion = progress * progress * (2 - progress)
            let point = Self.point(on: particle, at: motion)
            let tail = Self.point(on: particle, at: max(0, motion - 0.02 * sin(.pi * progress)))
            context.setAlpha(opacity * 0.31)
            context.setStrokeColor(particle.color)
            context.setLineWidth(particle.radius * 0.82)
            context.move(to: tail)
            context.addLine(to: point)
            context.strokePath()
            context.setAlpha(opacity)
            context.setFillColor(particle.color)
            let radius = particle.radius * (1 - progress * 0.43)
            context.fillEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        }
        context.setAlpha(1)
    }

    private func drawMark(_ context: CGContext, time: CGFloat) {
        let material = Self.ease(1.99, 2.73, time)
        let reveal = Self.ease(1.20, 1.92, time)
        let iconBlend = icon == nil ? 0 : Self.ease(2.24, 2.86, time)
        let merge = Self.ease(2.03, 2.72, time)

        if material > 0 {
            let square = centerRect(side: 100 + 41 * material)
            let plate = CGPath(roundedRect: square, cornerWidth: 18 + 16 * material, cornerHeight: 18 + 16 * material, transform: nil)
            context.saveGState()
            context.setAlpha(material * (1 - iconBlend))
            context.addPath(plate)
            context.clip()
            context.drawLinearGradient(gradients.icon, start: CGPoint(x: square.minX, y: square.maxY),
                                       end: CGPoint(x: square.maxX, y: square.minY), options: [])
            if let noise {
                // Keep the grain on the moving plate so the surrounding pixels stay clear.
                let phase = Int(time * 12)
                context.draw(noise, in: CGRect(x: (phase * 37) % 127, y: (phase * 19) % 127,
                                               width: 128, height: 128), byTiling: true)
            }
            context.restoreGState()
            context.setAlpha(material * (1 - iconBlend) * 0.46)
            context.setStrokeColor(Self.color(0xb0a4dd))
            context.setLineWidth(1)
            context.addPath(plate)
            context.strokePath()
        }

        let ring = Self.ease(1.52, 2.48, time)
        let signal = sin(.pi * ring) * 0.16
        if signal > 0.01 {
            context.setAlpha(signal)
            context.setStrokeColor(Self.color(0xa79ad2))
            context.setLineWidth(0.8)
            context.strokeEllipse(in: centerRect(side: 116 + ring * 144))
        }

        for (index, rect) in glyph.enumerated() {
            let start = 1.27 + CGFloat(index) * 0.095
            let appearance = Self.ease(start, start + 0.37, time)
            let tile = rect.insetBy(dx: merge * 1.9, dy: merge * 1.9)
            let corner = 7 + merge * 4
            let path = CGPath(roundedRect: tile, cornerWidth: corner, cornerHeight: corner, transform: nil)
            let accent = index == 1
            context.setAlpha(appearance * (1 - iconBlend) * (accent ? 0.38 + 0.35 * merge : 0.09 + 0.67 * merge))
            context.setFillColor(Self.color(accent ? 0xa1aef1 : 0xe1d9f3))
            context.addPath(path)
            context.fillPath()
            context.setAlpha(reveal * appearance * (1 - iconBlend) * 0.83)
            context.setStrokeColor(Self.color(accent ? 0xb9c4fa : 0xcfc4ea))
            context.setLineWidth(1.35)
            context.addPath(path)
            context.strokePath()
        }

        if let icon, iconBlend > 0 {
            context.setAlpha(iconBlend)
            let settle = Self.ease(2.56, 3.04, time)
            context.draw(icon, in: centerRect(side: 170 + 5 * (1 - settle)))
        }
        context.setAlpha(1)
    }

    private func drawWordmark(_ context: CGContext, time: CGFloat) {
        let appearance = Self.ease(2.45, 3.16, time)
        guard appearance > 0 else { return }
        context.saveGState()
        context.setAlpha(appearance)
        context.setShadow(offset: CGSize(width: 0, height: -1), blur: 5, color: Self.color(0x160e26, alpha: 0.8))
        let width = CGFloat(CTLineGetTypographicBounds(wordmark, nil, nil, nil))
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: center.x - width / 2, y: center.y - 125 - 11 * (1 - appearance))
        CTLineDraw(wordmark, context)
        context.restoreGState()
    }

    private func centerRect(side: CGFloat) -> CGRect {
        CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    }

    private static func point(on particle: Particle, at progress: CGFloat) -> CGPoint {
        let left = 1 - progress
        return CGPoint(x: left * left * particle.origin.x + 2 * left * progress * particle.control.x + progress * progress * particle.target.x,
                       y: left * left * particle.origin.y + 2 * left * progress * particle.control.y + progress * progress * particle.target.y)
    }

    private static func ease(_ from: CGFloat, _ to: CGFloat, _ time: CGFloat) -> CGFloat {
        let progress = min(1, max(0, (time - from) / (to - from)))
        return progress * progress * (3 - 2 * progress)
    }

    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    private static func color(_ rgb: UInt32, alpha: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: colorSpace, components: [CGFloat((rgb >> 16) & 255) / 255,
            CGFloat((rgb >> 8) & 255) / 255, CGFloat(rgb & 255) / 255, alpha])!
    }

    private static func gradient(_ colors: [UInt32], alpha: [CGFloat]? = nil, stops: [CGFloat]) -> CGGradient {
        let values = colors.enumerated().map { color($0.element, alpha: alpha?[$0.offset] ?? 1) }
        return CGGradient(colorsSpace: colorSpace, colors: values as CFArray, locations: stops)!
    }

    private static func makeNoise() -> CGImage? {
        let size = 256
        var random = LaunchRandom(seed: 6_039)
        var bytes: [UInt8] = []
        bytes.reserveCapacity(size * size * 4)
        for _ in 0..<(size * size) {
            let sample = random.next() - 0.5
            let opacity = UInt8(abs(sample) * 28)
            let value: UInt8 = sample > 0 ? opacity : 0
            bytes.append(contentsOf: [value, value, value, opacity])
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                       space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

private struct LaunchRandom {
    var seed: UInt64

    mutating func next() -> CGFloat {
        seed = seed &* 2_862_933_555_777_941_757 &+ 3_037_000_493
        return CGFloat(seed >> 40) / 16_777_216
    }
}

private final class LaunchSplashWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private final class LaunchSplashView: NSView {
    let scene: LaunchSplashScene
    var elapsed: TimeInterval = 0
    var onDismiss: (() -> Void)?

    init(frame: CGRect, scene: LaunchSplashScene) {
        self.scene = scene
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("MakeTools")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }
    override func draw(_ dirtyRect: CGRect) {
        if let context = NSGraphicsContext.current?.cgContext {
            scene.draw(in: context, bounds: bounds, elapsed: elapsed)
        }
    }

    override func mouseDown(with event: NSEvent) { onDismiss?() }

    override func cancelOperation(_ sender: Any?) { onDismiss?() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { cancelOperation(nil) }
        else { super.keyDown(with: event) }
    }
}

final class LaunchSplash {
    private let window: NSWindow
    private let view: LaunchSplashView
    private var timer: Timer?
    private var onFinish: (() -> Void)?

    init() {
        let width = min(800, (NSScreen.main?.visibleFrame.width ?? 900) - 48)
        let frame = CGRect(x: 0, y: 0, width: width, height: width * 9 / 16)
        window = LaunchSplashWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        view = LaunchSplashView(frame: frame, scene: LaunchSplashScene(icon: NSApp.applicationIconImage))
        window.contentView = view
        window.title = "MakeTools"
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.initialFirstResponder = view
        view.onDismiss = { [weak self] in self?.finish() }
    }

    deinit { timer?.invalidate() }

    func show(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        window.center()
        window.makeKeyAndOrderFront(nil)
        let started = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / Double(LaunchSplashScene.frameRate), repeats: true) { [weak self] _ in
            self?.update(elapsed: CACurrentMediaTime() - started)
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func dismiss() {
        timer?.invalidate()
        timer = nil
        onFinish = nil
        window.orderOut(nil)
    }

    private func update(elapsed: TimeInterval) {
        let duration = LaunchSplashScene.duration
        if elapsed >= duration || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            finish()
            return
        }
        view.elapsed = elapsed
        view.needsDisplay = true
        if elapsed > duration - 0.17 { window.alphaValue = (duration - elapsed) / 0.17 }
    }

    private func finish() {
        let completion = onFinish
        dismiss()
        completion?()
    }
}
