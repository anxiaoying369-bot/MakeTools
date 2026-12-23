import AppKit
import QuartzCore

final class IslandFolderPathField: NSTextField {
    override var needsPanelToBecomeKey: Bool { true }
}

enum IslandColors {
    static let shell = NSColor(srgbRed: 0.024, green: 0.031, blue: 0.055, alpha: 1)
    static let expanded = NSColor(srgbRed: 0.078, green: 0.102, blue: 0.165, alpha: 0.96)
    static let card = NSColor(srgbRed: 0.118, green: 0.149, blue: 0.227, alpha: 0.88)
    static let stroke = NSColor(srgbRed: 0.68, green: 0.80, blue: 1, alpha: 0.20)
    static let accent = NSColor(srgbRed: 0.31, green: 0.66, blue: 1.0, alpha: 1)
    static let text = NSColor(srgbRed: 0.92, green: 0.95, blue: 1, alpha: 1)
    static let mutedText = NSColor(srgbRed: 0.64, green: 0.71, blue: 0.82, alpha: 1)
    static let control = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.08)
    static let controlBorder = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14)
}

final class IslandGlassBackdrop: NSVisualEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

struct IslandMaterialPalette {
    let shell: NSColor
    let expanded: NSColor
    let card: NSColor
    let stroke: NSColor
    let swatchDot: NSColor

    init(material: DynamicIslandMaterial, translucent: Bool) {
        func color(_ hex: Int, alpha: CGFloat = 1) -> NSColor {
            NSColor(srgbHex: hex, alpha: alpha)
        }

        switch material {
        case .midnight:
            (shell, expanded, card, stroke, swatchDot) = (
                IslandColors.shell, IslandColors.expanded, IslandColors.card, IslandColors.stroke,
                color(0x4DA8FF)
            )
        case .frostedGlass:
            (shell, expanded, card, stroke, swatchDot) = translucent
                ? (color(0x162238, alpha: 0.56), color(0x1c2b47, alpha: 0.60),
                   color(0x27395c, alpha: 0.48), color(0xe6f0ff, alpha: 0.36), color(0xdbe8ff))
                : (color(0x1e2c45), color(0x273857), color(0x324669), color(0xe6f0ff, alpha: 0.30), color(0xdbe8ff))
        case .graphite:
            (shell, expanded, card, stroke, swatchDot) = (
                color(0x0d0e11), color(0x191b20, alpha: 0.96), color(0x24272f, alpha: 0.92),
                color(0xebeef5, alpha: 0.22), color(0x9ca3af)
            )
        case .warmAmber:
            (shell, expanded, card, stroke, swatchDot) = (
                color(0x1c120d), color(0x281a13, alpha: 0.96), color(0x38251b, alpha: 0.92),
                color(0xffc48a, alpha: 0.30), color(0xf59e0b)
            )
        }
    }
}

/// Dark rounded Bento tile inside the expanded Dynamic Island (direct Auto Layout, no NSBox.contentView).
final class IslandCardView: NSView {
    var palette = IslandMaterialPalette(material: .midnight, translucent: false) {
        didSet { needsDisplay = true }
    }
    var isDropHighlighted: Bool = false {
        didSet { needsDisplay = true; layer?.setNeedsDisplay() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.masksToBounds = true
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = 14
        layer?.borderWidth = isDropHighlighted ? 1.5 : 0.85
        layer?.backgroundColor = palette.card.cgColor
        layer?.borderColor = isDropHighlighted
            ? IslandColors.accent.cgColor
            : palette.stroke.cgColor
    }
}

/// macOS Control Center style thick pill volume slider cell with embedded speaker icon.
final class IslandPillSliderCell: NSSliderCell {
    var symbolName: String = "speaker.wave.2.fill"

    override func barRect(flipped: Bool) -> NSRect {
        guard let controlView else { return super.barRect(flipped: flipped) }
        let height: CGFloat = min(30, controlView.bounds.height)
        return NSRect(x: 0, y: (controlView.bounds.height - height) / 2, width: controlView.bounds.width, height: height)
    }

    override func drawBar(inside rect: NSRect, flipped: Bool) {
        let radius = rect.height / 2
        let trackPath = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        NSColor(white: 1.0, alpha: 0.12).setFill()
        trackPath.fill()

        let fraction = maxValue > minValue ? CGFloat((doubleValue - minValue) / (maxValue - minValue)) : 0
        let clamped = min(1, max(0, fraction))
        var filledWidth: CGFloat = 0
        if clamped > 0.005 {
            filledWidth = max(rect.height, rect.width * clamped)
            let fillRect = NSRect(x: rect.minX, y: rect.minY, width: min(rect.width, filledWidth), height: rect.height)
            NSGraphicsContext.saveGraphicsState()
            trackPath.addClip()
            NSColor(srgbRed: 0.92, green: 0.95, blue: 0.99, alpha: isEnabled ? 0.96 : 0.35).setFill()
            NSBezierPath(roundedRect: fillRect, xRadius: radius, yRadius: radius).fill()
            NSGraphicsContext.restoreGraphicsState()
        }

        NSColor(white: 1.0, alpha: 0.16).setStroke()
        trackPath.lineWidth = 0.75
        trackPath.stroke()

        // Embedded speaker symbol inside the left side of the pill track
        if let raw = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            let icon = raw.withSymbolConfiguration(config) ?? raw
            let tint: NSColor = filledWidth >= 26
                ? NSColor(srgbRed: 0.14, green: 0.20, blue: 0.32, alpha: isEnabled ? 0.92 : 0.45)
                : NSColor(white: 0.85, alpha: isEnabled ? 0.90 : 0.40)
            let iconSize = icon.size
            let drawRect = NSRect(
                x: rect.minX + 10,
                y: rect.midY - iconSize.height / 2,
                width: iconSize.width,
                height: iconSize.height
            )
            let tinted = NSImage(size: iconSize, flipped: false) { bounds in
                icon.draw(in: bounds)
                tint.set()
                bounds.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: drawRect)
        }
    }

    override func drawKnob(_ knobRect: NSRect) {
        // Control-Center pill bar renders its fill directly without a protruding knob.
    }
}

/// Glowing semicircular arc progress gauge for the Focus Timer card.
final class IslandArcGaugeView: NSView {
    var progress: Double = 0.65 {
        didSet {
            let clamped = progress.isFinite ? min(1, max(0.04, progress)) : 0.04
            progressLayer.strokeEnd = CGFloat(clamped)
        }
    }

    private let trackLayer = CAShapeLayer()
    private let progressLayer = CAShapeLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        trackLayer.fillColor = NSColor.clear.cgColor
        trackLayer.strokeColor = NSColor(white: 1.0, alpha: 0.14).cgColor
        trackLayer.lineWidth = 6
        trackLayer.lineCap = .round

        progressLayer.fillColor = NSColor.clear.cgColor
        progressLayer.strokeColor = NSColor(srgbRed: 1.0, green: 0.65, blue: 0.22, alpha: 1.0).cgColor
        progressLayer.lineWidth = 6
        progressLayer.lineCap = .round
        progressLayer.shadowColor = NSColor(srgbRed: 1.0, green: 0.58, blue: 0.12, alpha: 1.0).cgColor
        progressLayer.shadowRadius = 7
        progressLayer.shadowOpacity = 0.78
        progressLayer.shadowOffset = .zero
        progressLayer.strokeEnd = 0.65

        layer?.addSublayer(trackLayer)
        layer?.addSublayer(progressLayer)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 56),
            heightAnchor.constraint(equalToConstant: 30)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        let center = CGPoint(x: bounds.midX, y: 4)
        let radius = min(bounds.width / 2 - 4, bounds.height - 6)
        guard radius > 2 else { return }
        let path = CGMutablePath()
        path.addArc(center: center, radius: radius, startAngle: .pi, endAngle: 0, clockwise: true)
        trackLayer.path = path
        progressLayer.path = path
    }
}

/// Tactile dashed glass drop-zone framing the file shelf grid.
final class IslandDashedZoneView: NSView {
    private let dashLayer = CAShapeLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = 10
        layer?.backgroundColor = NSColor(white: 0.0, alpha: 0.18).cgColor
        dashLayer.fillColor = NSColor.clear.cgColor
        dashLayer.strokeColor = NSColor(white: 1.0, alpha: 0.22).cgColor
        dashLayer.lineWidth = 1
        dashLayer.lineDashPattern = [4, 3]
        layer?.addSublayer(dashLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        dashLayer.frame = bounds
        dashLayer.path = CGPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 10, cornerHeight: 10, transform: nil)
    }
}


/// Capsule progress meter supporting solid or smooth horizontal gradient fills.
final class IslandProgressBar: NSView {
    var progress: Double = 0 {
        didSet {
            let clamped = Self.normalized(progress)
            guard clamped != Self.normalized(oldValue) else { return }
            fillWidthConstraint?.isActive = false
            fillWidthConstraint = clamped == 0
                ? fillView.widthAnchor.constraint(equalToConstant: 0)
                : fillView.widthAnchor.constraint(equalTo: widthAnchor, multiplier: clamped)
            fillWidthConstraint?.isActive = true
            needsLayout = true
        }
    }

    var fillColor: NSColor = .systemTeal {
        didSet {
            gradientColors = nil
            gradientLayer.isHidden = true
            fillView.layer?.backgroundColor = fillColor.cgColor
        }
    }

    var gradientColors: [NSColor]? {
        didSet {
            if let colors = gradientColors, colors.count >= 2 {
                gradientLayer.colors = colors.map(\.cgColor)
                gradientLayer.isHidden = false
                fillView.layer?.backgroundColor = NSColor.clear.cgColor
            } else {
                gradientLayer.isHidden = true
                fillView.layer?.backgroundColor = fillColor.cgColor
            }
        }
    }

    private let barHeight: CGFloat
    private let fillView = NSView()
    private let gradientLayer = CAGradientLayer()
    private var fillWidthConstraint: NSLayoutConstraint?

    private static func normalized(_ value: Double) -> Double {
        value.isFinite ? min(1, max(0, value)) : 0
    }

    init(height: CGFloat = 7) {
        self.barHeight = height
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = height / 2
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.11).cgColor

        fillView.wantsLayer = true
        fillView.layer?.cornerRadius = height / 2
        fillView.layer?.masksToBounds = true
        fillView.layer?.backgroundColor = fillColor.cgColor
        fillView.translatesAutoresizingMaskIntoConstraints = false

        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        gradientLayer.isHidden = true
        fillView.layer?.addSublayer(gradientLayer)

        addSubview(fillView)

        let widthC = fillView.widthAnchor.constraint(equalToConstant: 0)
        fillWidthConstraint = widthC
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: height),
            fillView.topAnchor.constraint(equalTo: topAnchor),
            fillView.bottomAnchor.constraint(equalTo: bottomAnchor),
            fillView.leadingAnchor.constraint(equalTo: leadingAnchor),
            widthC
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = fillView.bounds
        gradientLayer.cornerRadius = barHeight / 2
        CATransaction.commit()
    }
}

/// Shared pointer and press feedback for the overlay's borderless controls.
class IslandButton: NSButton {
    var normalBackground = IslandColors.control {
        didSet {
            if oldValue != normalBackground { updateBackground() }
        }
    }

    private var pointerTracking: NSTrackingArea?
    private var isHovered = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        installHoverTrackingArea(&pointerTracking, activeAlways: true)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        isHovered = false
        updateBackground()
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
        updateBackground(animated: true)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
        updateBackground(animated: true)
    }

    override func highlight(_ flag: Bool) {
        super.highlight(flag)
        updateBackground(animated: true)
    }

    private func updateBackground(animated: Bool = false) {
        guard let layer else { return }
        let color: NSColor
        if isHighlighted {
            color = normalBackground.blended(withFraction: 0.22, of: .white) ?? normalBackground
        } else if isHovered {
            color = normalBackground.blended(withFraction: 0.10, of: .white) ?? normalBackground
        } else {
            color = normalBackground
        }

        let previous = layer.presentation()?.backgroundColor ?? layer.backgroundColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.backgroundColor = color.cgColor
        CATransaction.commit()

        if animated && ToolAppearance.allowsMotion {
            let animation = CABasicAnimation(keyPath: "backgroundColor")
            animation.fromValue = previous
            animation.toValue = color.cgColor
            animation.duration = 0.14
            layer.add(animation, forKey: "pointerFeedback")
        }
    }
}

/// Strictly circular SF Symbol icon button for the Dynamic Island.
final class IslandIconButton: IslandButton {
    private let diameter: CGFloat
    private var currentSymbolName: String?
    private var currentPointSize: CGFloat = 0

    init(
        symbolName: String,
        accessibilityLabel: String,
        diameter: CGFloat = 22,
        pointSize: CGFloat = 10.5,
        target: AnyObject?,
        action: Selector?
    ) {
        self.diameter = diameter
        super.init(frame: .zero)
        self.title = ""
        self.target = target
        self.action = action
        self.isBordered = false
        self.bezelStyle = .regularSquare
        self.refusesFirstResponder = true
        self.imagePosition = .imageOnly
        self.toolTip = accessibilityLabel
        self.setAccessibilityLabel(accessibilityLabel)
        self.contentTintColor = .white
        self.wantsLayer = true
        self.layer?.masksToBounds = true
        self.layer?.cornerRadius = diameter / 2
        self.layer?.borderWidth = 0.75
        self.layer?.borderColor = IslandColors.controlBorder.cgColor
        self.layer?.backgroundColor = normalBackground.cgColor
        self.translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: diameter),
            heightAnchor.constraint(equalToConstant: diameter)
        ])
        setSymbol(symbolName, pointSize: pointSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSymbol(_ symbolName: String, pointSize: CGFloat = 10.5) {
        guard currentSymbolName != symbolName || currentPointSize != pointSize else { return }
        currentSymbolName = symbolName
        currentPointSize = pointSize
        let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: toolTip)
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
        self.image = img?.withSymbolConfiguration(config)
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: diameter, height: diameter)
    }
}

/// Compact dark pill chip button used for timer presets, keep-awake toggle, header pills, and footer actions.
final class IslandChipButton: IslandButton {
    var textColor: NSColor = NSColor(white: 0.92, alpha: 1.0) {
        didSet { updateAttributedTitle(fontSize: font?.pointSize ?? 10.5) }
    }

    var isSelectedStyle: Bool = false {
        didSet {
            guard oldValue != isSelectedStyle else { return }
            normalBackground = isSelectedStyle ? NSColor(white: 1.0, alpha: 0.18) : IslandColors.control
            layer?.borderColor = (isSelectedStyle ? NSColor(white: 1.0, alpha: 0.36) : IslandColors.controlBorder).cgColor
            textColor = isSelectedStyle ? .white : NSColor(white: 0.86, alpha: 1.0)
        }
    }

    private let horizontalPadding: CGFloat
    private let fixedHeight: CGFloat
    private let hasLeadingSymbol: Bool

    init(
        title: String,
        symbolName: String? = nil,
        fontSize: CGFloat = 10.5,
        horizontalPadding: CGFloat = 10,
        height: CGFloat = 20,
        target: AnyObject?,
        action: Selector?
    ) {
        self.horizontalPadding = horizontalPadding
        self.fixedHeight = height
        self.hasLeadingSymbol = symbolName != nil
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        self.isBordered = false
        self.bezelStyle = .regularSquare
        self.refusesFirstResponder = true
        self.font = .monospacedDigitSystemFont(ofSize: fontSize, weight: .medium)
        self.wantsLayer = true
        self.layer?.cornerCurve = .continuous
        self.layer?.cornerRadius = height / 2
        self.layer?.borderWidth = 0.75
        self.layer?.borderColor = IslandColors.controlBorder.cgColor
        self.layer?.backgroundColor = normalBackground.cgColor
        if let symbolName {
            let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
            let config = NSImage.SymbolConfiguration(pointSize: max(9, fontSize - 0.5), weight: .medium)
            self.image = img?.withSymbolConfiguration(config)
            self.imagePosition = .imageLeading
            self.imageHugsTitle = true
            self.contentTintColor = NSColor(white: 0.88, alpha: 1.0)
        }
        updateAttributedTitle(fontSize: fontSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func updateAttributedTitle(fontSize: CGFloat) {
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .medium),
                .foregroundColor: textColor
            ]
        )
    }

    override var title: String {
        didSet {
            updateAttributedTitle(fontSize: font?.pointSize ?? 10.5)
        }
    }

    override var intrinsicContentSize: NSSize {
        let base = super.intrinsicContentSize
        let extra = hasLeadingSymbol ? horizontalPadding + 6 : horizontalPadding
        return NSSize(width: base.width + extra, height: fixedHeight)
    }
}

/// Full-width dark pill row button for the Quick Tools Bento card.
final class IslandQuickToolRowButton: IslandButton {
    private let leadingDot = NSView()
    private let leadingIcon = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")

    init(symbolName: String? = nil, usesStatusDot: Bool = false, target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.target = target
        self.action = action
        self.title = ""
        self.isBordered = false
        self.bezelStyle = .regularSquare
        self.refusesFirstResponder = true
        self.normalBackground = NSColor(white: 1.0, alpha: 0.065)
        self.wantsLayer = true
        self.layer?.cornerCurve = .continuous
        self.layer?.cornerRadius = 8
        self.layer?.borderWidth = 0.75
        self.layer?.borderColor = NSColor(white: 1.0, alpha: 0.11).cgColor
        self.layer?.backgroundColor = normalBackground.cgColor
        self.translatesAutoresizingMaskIntoConstraints = false

        leadingDot.wantsLayer = true
        leadingDot.layer?.cornerRadius = 3.5
        leadingDot.layer?.backgroundColor = NSColor(white: 0.62, alpha: 1.0).cgColor
        leadingDot.translatesAutoresizingMaskIntoConstraints = false
        leadingDot.isHidden = !usesStatusDot

        leadingIcon.translatesAutoresizingMaskIntoConstraints = false
        leadingIcon.contentTintColor = NSColor(white: 0.78, alpha: 1.0)
        if let symbolName {
            let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
            leadingIcon.image = img?.withSymbolConfiguration(.init(pointSize: 10.5, weight: .semibold))
        }
        leadingIcon.isHidden = usesStatusDot || symbolName == nil

        titleLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        titleLabel.textColor = IslandColors.text
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [leadingDot, leadingIcon, titleLabel])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 24),
            leadingDot.widthAnchor.constraint(equalToConstant: 7),
            leadingDot.heightAnchor.constraint(equalToConstant: 7),
            leadingIcon.widthAnchor.constraint(equalToConstant: 12),
            leadingIcon.heightAnchor.constraint(equalToConstant: 12),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            row.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(text: String, dotColor: NSColor? = nil, active: Bool = false) {
        titleLabel.stringValue = text
        toolTip = text
        setAccessibilityLabel(text)
        if let dotColor {
            leadingDot.layer?.backgroundColor = dotColor.cgColor
            leadingDot.layer?.shadowColor = dotColor.cgColor
            leadingDot.layer?.shadowRadius = active ? 4 : 0
            leadingDot.layer?.shadowOpacity = active ? 0.85 : 0
            leadingDot.layer?.shadowOffset = .zero
        }
        normalBackground = active ? IslandColors.accent.withAlphaComponent(0.16) : NSColor(white: 1.0, alpha: 0.065)
        layer?.borderColor = (active ? IslandColors.accent.withAlphaComponent(0.42) : NSColor(white: 1.0, alpha: 0.11)).cgColor
    }
}

/// Visual pill swatch button for choosing one of the 4 Dynamic Island material themes.
final class IslandMaterialSwatchButton: NSButton {
    let material: DynamicIslandMaterial
    var isSelectedSwatch: Bool = false {
        didSet { updateAppearance() }
    }

    private let dotView = NSView()
    private let titleField = NSTextField(labelWithString: "")

    init(material: DynamicIslandMaterial, target: AnyObject?, action: Selector?) {
        self.material = material
        super.init(frame: .zero)
        self.target = target
        self.action = action
        self.title = ""
        self.isBordered = false
        self.bezelStyle = .regularSquare
        self.wantsLayer = true
        self.translatesAutoresizingMaskIntoConstraints = false
        self.setAccessibilityLabel(material.title)

        let palette = IslandMaterialPalette(material: material, translucent: false)
        dotView.wantsLayer = true
        dotView.layer?.cornerRadius = 4
        dotView.layer?.backgroundColor = palette.swatchDot.cgColor
        dotView.translatesAutoresizingMaskIntoConstraints = false

        titleField.stringValue = material.title
        titleField.font = .systemFont(ofSize: 12, weight: .medium)
        titleField.textColor = .white
        titleField.lineBreakMode = .byTruncatingTail
        titleField.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [dotView, titleField])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 32),
            dotView.widthAnchor.constraint(equalToConstant: 8),
            dotView.heightAnchor.constraint(equalToConstant: 8),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
            row.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        updateAppearance()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func updateAppearance() {
        let palette = IslandMaterialPalette(material: material, translucent: false)
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = 10
        layer?.backgroundColor = palette.expanded.cgColor
        layer?.borderWidth = isSelectedSwatch ? 1.8 : 0.9
        layer?.borderColor = (isSelectedSwatch ? IslandColors.accent : palette.stroke).cgColor
    }
}

/// Cached preview payload for staged shelf files.
