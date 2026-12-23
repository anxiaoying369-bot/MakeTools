import AppKit
import QuartzCore

enum ToolAppearance {
    static let canvas = adaptive(light: 0xf5f7fa, dark: 0x0f1117)
    static let rail = adaptive(light: 0xedf0f7, dark: 0x131620)
    static let surface = adaptive(light: 0xffffff, dark: 0x171a23)
    static let elevatedSurface = adaptive(light: 0xf8fafc, dark: 0x1e2230)
    static let line = adaptiveRGBA(
        light: (0.06, 0.09, 0.16, 0.09),
        dark: (1.0, 1.0, 1.0, 0.085)
    )
    static let strongLine = adaptiveRGBA(
        light: (0.06, 0.09, 0.16, 0.14),
        dark: (1.0, 1.0, 1.0, 0.14)
    )
    static let accent = adaptive(light: 0x3b66f5, dark: 0x5e81ff)
    static let tint = adaptiveRGBA(
        light: (0.23, 0.40, 0.96, 0.10),
        dark: (0.37, 0.51, 1.0, 0.20)
    )
    static let emerald = adaptive(light: 0x10b981, dark: 0x34d399)
    static let amber = adaptive(light: 0xd97706, dark: 0xfbbf24)
    static let coral = adaptive(light: 0xe11d48, dark: 0xfb7185)

    static func adaptive(light: Int, dark: Int, alpha: CGFloat = 1) -> NSColor {
        NSColor(name: nil) { appearance in
            NSColor(srgbHex: appearance.isDark ? dark : light, alpha: alpha)
        }
    }

    static func adaptiveRGBA(
        light: (CGFloat, CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat, CGFloat)
    ) -> NSColor {
        NSColor(name: nil) { appearance in
            let c = appearance.isDark ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: c.3)
        }
    }

    static func section(_ content: NSView, fill: NSColor = surface, inset: CGFloat = 18) -> NSView {
        let card = ToolSurfaceView(fill: fill, radius: 16, border: line, elevated: true)
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: inset),
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: inset),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -inset),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -inset)
        ])
        return card
    }

    static var allowsMotion: Bool {
        !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static let timing = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)

    static func reveal(_ view: NSView, from opacity: Float = 0.45, duration: CFTimeInterval = 0.22) {
        guard allowsMotion else { return }
        view.wantsLayer = true
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = opacity
        animation.toValue = 1
        animation.duration = duration
        animation.timingFunction = timing
        view.layer?.add(animation, forKey: "reveal")
    }

    static func icon(_ name: String, size: CGFloat, tint: NSColor = accent) -> NSImageView {
        let view = NSImageView()
        view.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        view.symbolConfiguration = .init(pointSize: size, weight: .semibold)
        view.contentTintColor = tint
        view.setAccessibilityElement(false)
        return view
    }

    static func tile(_ name: String, side: CGFloat, size: CGFloat, tintColor: NSColor = accent, fillColor: NSColor = tint) -> NSView {
        let tile = ToolSurfaceView(fill: fillColor, radius: side * 0.28, border: nil)
        let iconView = icon(name, size: size, tint: tintColor)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        tile.addSubview(iconView)
        NSLayoutConstraint.activate([
            tile.widthAnchor.constraint(equalToConstant: side),
            tile.heightAnchor.constraint(equalToConstant: side),
            iconView.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: tile.centerYAnchor)
        ])
        return tile
    }

    static func configure(_ button: NSButton, symbol: String) {
        button.bezelStyle = .rounded
        button.font = .systemFont(ofSize: 12.5, weight: .medium)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .medium))
        button.imagePosition = .imageLeading
    }

    static func configurePrimary(_ button: NSButton, symbol: String? = nil) {
        button.bezelStyle = .rounded
        button.bezelColor = accent
        button.contentTintColor = .white
        button.font = .systemFont(ofSize: 12.5, weight: .semibold)
        if let symbol {
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
            button.imagePosition = .imageLeading
        }
    }

    static func header(title: String, subtitle: String, symbol: String, badge: NSView? = nil) -> NSView {
        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 26, weight: .bold)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.isSelectable = true

        let subtitleLabel = NSTextField(wrappingLabelWithString: subtitle)
        subtitleLabel.font = .systemFont(ofSize: 13)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.isSelectable = true
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let labels = NSStackView(views: [titleLabel, subtitleLabel])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 4
        labels.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)
        subtitleLabel.widthAnchor.constraint(equalTo: labels.widthAnchor).isActive = true

        let row = NSStackView(views: [labels])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14

        if let badge {
            badge.setContentCompressionResistancePriority(.required, for: .horizontal)
            badge.setContentHuggingPriority(.required, for: .horizontal)
            row.addArrangedSubview(badge)
        } else {
            let glyph = tile(symbol, side: 44, size: 20)
            glyph.setContentCompressionResistancePriority(.required, for: .horizontal)
            row.addArrangedSubview(glyph)
        }

        let container = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: container.topAnchor, constant: 2),
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -2)
        ])
        return container
    }

    static func documentToolbar(
        filename: NSTextField,
        context: NSTextField,
        buttons: [NSButton],
        insets: NSEdgeInsets
    ) -> NSView {
        filename.font = .systemFont(ofSize: 14, weight: .semibold)
        context.font = .systemFont(ofSize: 11.5)
        context.textColor = .secondaryLabelColor

        for label in [filename, context] {
            label.lineBreakMode = .byTruncatingMiddle
            label.isSelectable = true
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }

        let titles = NSStackView(views: [filename, context])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 2
        titles.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)
        for label in [filename, context] {
            label.widthAnchor.constraint(equalTo: titles.widthAnchor).isActive = true
        }
        let heading = NSStackView(views: [tile("doc.richtext", side: 34, size: 16), titles])
        heading.orientation = .horizontal
        heading.alignment = .centerY
        heading.spacing = 11

        let actions = NSStackView(views: buttons)
        actions.orientation = .horizontal
        actions.alignment = .centerY
        actions.spacing = 8

        let stack = NSStackView(views: [heading, actions])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        let toolbar = ToolSurfaceView(fill: surface, radius: 0, border: nil)
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        toolbar.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: toolbar.leadingAnchor, constant: insets.left),
            stack.trailingAnchor.constraint(equalTo: toolbar.trailingAnchor, constant: -insets.right),
            stack.topAnchor.constraint(equalTo: toolbar.topAnchor, constant: insets.top),
            stack.bottomAnchor.constraint(equalTo: toolbar.bottomAnchor, constant: -insets.bottom),
            heading.widthAnchor.constraint(equalTo: stack.widthAnchor),
            actions.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor)
        ])
        return toolbar
    }

    static func configureCopy(_ button: NSButton, symbol: String) {
        configure(button, symbol: symbol)
        let title = button.title
        let originalWidth = button.intrinsicContentSize.width
        button.title = ClipboardHelper.copiedTitle
        let copiedWidth = button.intrinsicContentSize.width
        button.title = title
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: max(originalWidth, copiedWidth)).isActive = true
    }

    static func sectionTitle(_ title: String, symbol: String) -> NSView {
        let image = icon(symbol, size: 13.5, tint: accent)
        image.translatesAutoresizingMaskIntoConstraints = false
        let label = NSTextField(wrappingLabelWithString: title)
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.isSelectable = true
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let row = NSStackView(views: [image, label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        return row
    }
}

final class ToolStatusBadge: NSView {
    private let dot = NSView()
    private let label = NSTextField(labelWithString: "")
    private var tintColor: NSColor

    init(text: String, color: NSColor = ToolAppearance.emerald) {
        self.tintColor = color
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay

        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3.5
        dot.translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = text
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [dot, label])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 7),
            dot.heightAnchor.constraint(equalToConstant: 7),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 11),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -11)
        ])
        update(text: text, color: color)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func update(text: String, color: NSColor) {
        label.stringValue = text
        tintColor = color
        needsDisplay = true
    }

    override func updateLayer() {
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = bounds.height > 0 ? bounds.height / 2 : 12
        layer?.borderWidth = 1
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.isDark
            layer?.backgroundColor = tintColor.withAlphaComponent(isDark ? 0.14 : 0.11).cgColor
            layer?.borderColor = tintColor.withAlphaComponent(isDark ? 0.30 : 0.24).cgColor
            dot.layer?.backgroundColor = tintColor.cgColor
            label.textColor = tintColor
        }
    }
}

final class ToolProgressBar: NSView {
    var progress: Double = 0 {
        didSet {
            let clamped = progress.isFinite ? min(1, max(0, progress)) : 0
            widthConstraint?.isActive = false
            widthConstraint = clamped == 0
                ? fillView.widthAnchor.constraint(equalToConstant: 0)
                : fillView.widthAnchor.constraint(equalTo: widthAnchor, multiplier: clamped)
            widthConstraint?.isActive = true
            needsLayout = true
        }
    }

    var fillColor: NSColor = ToolAppearance.accent {
        didSet { needsDisplay = true }
    }

    private let fillView = NSView()
    private var widthConstraint: NSLayoutConstraint?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        fillView.wantsLayer = true
        fillView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(fillView)

        let widthC = fillView.widthAnchor.constraint(equalToConstant: 0)
        widthConstraint = widthC
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 6),
            fillView.topAnchor.constraint(equalTo: topAnchor),
            fillView.bottomAnchor.constraint(equalTo: bottomAnchor),
            fillView.leadingAnchor.constraint(equalTo: leadingAnchor),
            widthC
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func updateLayer() {
        layer?.cornerRadius = 3
        layer?.masksToBounds = true
        fillView.layer?.cornerRadius = 3
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.isDark
            layer?.backgroundColor = (isDark ? NSColor(white: 1, alpha: 0.09) : NSColor(white: 0, alpha: 0.07)).cgColor
            fillView.layer?.backgroundColor = fillColor.cgColor
        }
    }
}

final class ToolSurfaceView: NSView {
    private let fill: NSColor
    private let radius: CGFloat
    private let border: NSColor?
    private let elevated: Bool

    init(
        fill: NSColor = ToolAppearance.surface,
        radius: CGFloat = 16,
        border: NSColor? = ToolAppearance.line,
        elevated: Bool = false
    ) {
        self.fill = fill
        self.radius = radius
        self.border = border
        self.elevated = elevated
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func updateLayer() {
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = radius
        layer?.borderWidth = border == nil ? 0 : 1
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.isDark
            layer?.backgroundColor = fill.cgColor
            layer?.borderColor = border?.cgColor
            if elevated && radius > 0 {
                layer?.masksToBounds = false
                layer?.shadowColor = NSColor.black.cgColor
                layer?.shadowOffset = CGSize(width: 0, height: isDark ? -3 : -2)
                layer?.shadowRadius = isDark ? 10 : 8
                layer?.shadowOpacity = isDark ? 0.24 : 0.055
            } else {
                layer?.shadowOpacity = 0
            }
        }
    }
}
