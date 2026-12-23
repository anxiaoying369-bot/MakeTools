import AppKit
import QuartzCore

final class CollapsedCountdownCardView: NSView {
    var onOpen: (() -> Void)?
    var onNext: (() -> Void)?
    var onDismiss: (() -> Void)?
    private(set) var isPointerHovered = false

    private let gradientLayer = CAGradientLayer()
    private let badgeView = NSView()
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let pagerButton = NSButton(title: "", target: nil, action: nil)
    private let dismissButton = NSButton(title: "×", target: nil, action: nil)
    private var tracking: NSTrackingArea?
    private var activeTheme: CountdownCardTheme = .celebration
    private var materialPalette = IslandMaterialPalette(material: .midnight, translucent: false)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = 14
        layer?.borderWidth = 1
        layer?.masksToBounds = true

        gradientLayer.startPoint = CGPoint(x: 0, y: 1)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0)
        layer?.insertSublayer(gradientLayer, at: 0)

        badgeView.wantsLayer = true
        badgeView.layer?.cornerCurve = .continuous
        badgeView.layer?.cornerRadius = 9
        badgeView.translatesAutoresizingMaskIntoConstraints = false

        iconView.symbolConfiguration = .init(pointSize: 12.5, weight: .semibold)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        badgeView.addSubview(iconView)

        titleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        subtitleLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.76)
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let textStack = NSStackView(views: [titleLabel, subtitleLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1.5
        textStack.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.widthAnchor.constraint(equalTo: textStack.widthAnchor).isActive = true
        subtitleLabel.widthAnchor.constraint(equalTo: textStack.widthAnchor).isActive = true

        pagerButton.isBordered = false
        pagerButton.bezelStyle = .regularSquare
        pagerButton.refusesFirstResponder = true
        pagerButton.wantsLayer = true
        pagerButton.layer?.cornerRadius = 9
        pagerButton.target = self
        pagerButton.action = #selector(handleNext)
        pagerButton.setContentHuggingPriority(.required, for: .horizontal)
        pagerButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        dismissButton.isBordered = false
        dismissButton.bezelStyle = .regularSquare
        dismissButton.refusesFirstResponder = true
        dismissButton.wantsLayer = true
        dismissButton.layer?.cornerRadius = 9
        dismissButton.font = .systemFont(ofSize: 12, weight: .semibold)
        dismissButton.contentTintColor = NSColor(white: 1.0, alpha: 0.85)
        dismissButton.attributedTitle = NSAttributedString(
            string: "×",
            attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor(white: 1.0, alpha: 0.85)]
        )
        dismissButton.alphaValue = 0.45
        dismissButton.toolTip = L10n.text("calendar.dismissTodayCard", "今日暂时隐藏")
        dismissButton.setAccessibilityLabel(L10n.text("calendar.dismissTodayCard", "今日暂时隐藏"))
        dismissButton.target = self
        dismissButton.action = #selector(handleDismiss)
        dismissButton.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [badgeView, textStack, pagerButton, dismissButton])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            badgeView.widthAnchor.constraint(equalToConstant: 28),
            badgeView.heightAnchor.constraint(equalToConstant: 28),
            iconView.centerXAnchor.constraint(equalTo: badgeView.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: badgeView.centerYAnchor),
            pagerButton.heightAnchor.constraint(equalToConstant: 20),
            dismissButton.widthAnchor.constraint(equalToConstant: 18),
            dismissButton.heightAnchor.constraint(equalToConstant: 18),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            row.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        CATransaction.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        installHoverTrackingArea(&tracking, activeAlways: true)
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isPointerHovered = true
        dismissButton.animator().alphaValue = 1.0
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isPointerHovered = false
        dismissButton.animator().alphaValue = 0.45
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point) else { return }
        if dismissButton.frame.contains(point) || pagerButton.frame.contains(point) { return }
        onOpen?()
    }

    func applyMaterial(_ palette: IslandMaterialPalette) {
        materialPalette = palette
        applyVisualStyle()
    }

    func configure(event: CalendarCountdownEvent, subtitle: String, index: Int, total: Int) {
        activeTheme = event.effectiveTheme
        titleLabel.stringValue = event.title
        subtitleLabel.stringValue = subtitle
        toolTip = "\(event.title) · \(subtitle)"
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("\(event.title) · \(subtitle)")

        let pillTitle = total > 1 ? " \(index + 1)/\(total) ▾ " : " \(L10n.text("calendar.today.71", "今天")) "
        let style = activeTheme.visualStyle
        pagerButton.attributedTitle = NSAttributedString(
            string: pillTitle,
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold),
                .foregroundColor: style.pillText
            ]
        )
        pagerButton.isEnabled = total > 1
        pagerButton.toolTip = total > 1
            ? L10n.text("calendar.switchTodayEvent", "点击切换下一条今日事件")
            : L10n.text("calendar.today", "就是今天")
        applyVisualStyle()
    }

    func preferredWidth(for title: String, subtitle: String, total: Int) -> CGFloat {
        let titleW = ceil(NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]).size().width)
        let subW = ceil(NSAttributedString(string: subtitle, attributes: [.font: NSFont.systemFont(ofSize: 10.5, weight: .medium)]).size().width)
        let textW = max(titleW, subW)
        let pillW: CGFloat = total > 1 ? 46 : 38
        // left 10 + badge 28 + gap 8 + text + gap 8 + pill + gap 8 + dismiss 18 + right 8 = 88 + pillW
        return min(328, max(240, 92 + pillW + textW))
    }

    private func applyVisualStyle() {
        let style = activeTheme.visualStyle
        if activeTheme == .minimal {
            gradientLayer.colors = [materialPalette.expanded.cgColor, materialPalette.shell.cgColor]
            layer?.borderColor = materialPalette.stroke.cgColor
        } else {
            gradientLayer.colors = [style.gradientStart.cgColor, style.gradientEnd.cgColor]
            layer?.borderColor = style.border.cgColor
        }
        badgeView.layer?.backgroundColor = style.badgeBackground.cgColor
        iconView.image = NSImage(systemSymbolName: activeTheme.symbolName, accessibilityDescription: activeTheme.title)
        iconView.contentTintColor = style.accent
        pagerButton.layer?.backgroundColor = style.badgeBackground.cgColor
    }

    @objc private func handleNext() { onNext?() }
    @objc private func handleDismiss() { onDismiss?() }
}

/// Main visual view rendered inside `DynamicIslandPanel` with authentic Apple Notch silhouette & 3x3 File Shelf.
