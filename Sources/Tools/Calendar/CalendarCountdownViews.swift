import AppKit
import EventKit
import QuartzCore



/// Live preview of how a countdown=0 event renders as a theme card beneath the Dynamic Island.
final class CalendarThemeCardPreview: NSView {
    private let gradientLayer = CAGradientLayer()
    private let badgeView = NSView()
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let statusPill = NSView()
    private let statusLabel = NSTextField(labelWithString: "")
    private var currentTheme: CountdownCardTheme = .celebration

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = 13
        layer?.borderWidth = 1
        layer?.masksToBounds = true

        gradientLayer.startPoint = CGPoint(x: 0, y: 1)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0)
        layer?.insertSublayer(gradientLayer, at: 0)

        badgeView.wantsLayer = true
        badgeView.layer?.cornerCurve = .continuous
        badgeView.layer?.cornerRadius = 9
        badgeView.translatesAutoresizingMaskIntoConstraints = false

        iconView.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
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

        statusPill.wantsLayer = true
        statusPill.layer?.cornerRadius = 10
        statusPill.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 10.5, weight: .semibold)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusPill.addSubview(statusLabel)

        let row = NSStackView(views: [badgeView, textStack, statusPill])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 9
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 46),
            badgeView.widthAnchor.constraint(equalToConstant: 30),
            badgeView.heightAnchor.constraint(equalToConstant: 30),
            iconView.centerXAnchor.constraint(equalTo: badgeView.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: badgeView.centerYAnchor),
            statusLabel.topAnchor.constraint(equalTo: statusPill.topAnchor, constant: 3),
            statusLabel.bottomAnchor.constraint(equalTo: statusPill.bottomAnchor, constant: -3),
            statusLabel.leadingAnchor.constraint(equalTo: statusPill.leadingAnchor, constant: 8),
            statusLabel.trailingAnchor.constraint(equalTo: statusPill.trailingAnchor, constant: -8),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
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

    func update(title: String, subtitle: String, theme: CountdownCardTheme, badgeText: String = L10n.text("calendar.today.71", "今天")) {
        currentTheme = theme
        let style = theme.visualStyle
        gradientLayer.colors = [style.gradientStart.cgColor, style.gradientEnd.cgColor]
        layer?.borderColor = style.border.cgColor
        badgeView.layer?.backgroundColor = style.badgeBackground.cgColor
        iconView.image = NSImage(systemSymbolName: theme.symbolName, accessibilityDescription: theme.title)
        iconView.contentTintColor = style.accent
        titleLabel.stringValue = title.isEmpty ? L10n.text("calendar.untitledCountdown", "未命名倒计时事件") : title
        subtitleLabel.stringValue = subtitle
        statusPill.layer?.backgroundColor = style.badgeBackground.cgColor
        statusLabel.stringValue = badgeText
        statusLabel.textColor = style.pillText
    }
}

/// Interactive row card for countdown events (both highlighted today cards and standard upcoming/past cards).
final class CalendarEventRowCard: NSView {
    var onSelect: (() -> Void)?
    var onEdit: (() -> Void)?

    private let isTodayCard: Bool
    private let theme: CountdownCardTheme
    private let gradientLayer = CAGradientLayer()
    private let editButton = NSButton(title: L10n.text("calendar.edit", "编辑"), target: nil, action: nil)
    private var isHovered = false
    private var tracking: NSTrackingArea?

    init(
        event: CalendarCountdownEvent,
        days: Int,
        dateDetail: String,
        isSelected: Bool,
        isTodayCard: Bool
    ) {
        self.isTodayCard = isTodayCard
        self.theme = event.effectiveTheme
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = 12
        layer?.borderWidth = isSelected ? 1.4 : 1
        layer?.masksToBounds = true

        let style = theme.visualStyle
        if isTodayCard {
            gradientLayer.startPoint = CGPoint(x: 0, y: 1)
            gradientLayer.endPoint = CGPoint(x: 1, y: 0)
            gradientLayer.colors = [style.gradientStart.cgColor, style.gradientEnd.cgColor]
            layer?.insertSublayer(gradientLayer, at: 0)
        }

        let badge = NSView()
        badge.wantsLayer = true
        badge.layer?.cornerCurve = .continuous
        badge.layer?.cornerRadius = 9
        badge.layer?.backgroundColor = style.badgeBackground.cgColor
        badge.translatesAutoresizingMaskIntoConstraints = false

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: theme.symbolName, accessibilityDescription: theme.title)
        icon.symbolConfiguration = .init(pointSize: 12.5, weight: .semibold)
        icon.contentTintColor = style.accent
        icon.translatesAutoresizingMaskIntoConstraints = false
        badge.addSubview(icon)

        let titleLabel = NSTextField(labelWithString: event.title)
        titleLabel.font = .systemFont(ofSize: 12.5, weight: .semibold)
        titleLabel.textColor = isTodayCard ? .white : .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let subLabel = NSTextField(labelWithString: dateDetail)
        subLabel.font = .systemFont(ofSize: 11)
        subLabel.textColor = isTodayCard ? NSColor(white: 1.0, alpha: 0.78) : .secondaryLabelColor
        subLabel.lineBreakMode = .byTruncatingTail
        subLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let textStack = NSStackView(views: [titleLabel, subLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.widthAnchor.constraint(equalTo: textStack.widthAnchor).isActive = true
        subLabel.widthAnchor.constraint(equalTo: textStack.widthAnchor).isActive = true

        editButton.bezelStyle = .rounded
        editButton.controlSize = .small
        editButton.font = .systemFont(ofSize: 11, weight: .medium)
        editButton.target = self
        editButton.action = #selector(handleEdit)
        editButton.alphaValue = 0
        editButton.setContentHuggingPriority(.required, for: .horizontal)

        let statusLabel = NSTextField(labelWithString: CalendarCountdown.status(for: days))
        statusLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        statusLabel.textColor = isTodayCard
            ? style.pillText
            : (days > 0 ? ToolAppearance.accent : .secondaryLabelColor)
        statusLabel.setContentHuggingPriority(.required, for: .horizontal)

        let row = NSStackView(views: [badge, textStack, editButton, statusLabel])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        if days < 0 { alphaValue = 0.72 }
        toolTip = "\(event.title) · \(dateDetail) · \(CalendarCountdown.status(for: days))"

        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 30),
            badge.heightAnchor.constraint(equalToConstant: 30),
            icon.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -9),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10)
        ])

        updateAppearance(selected: isSelected)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func updateAppearance(selected: Bool) {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if isTodayCard {
                layer?.borderColor = theme.visualStyle.border.cgColor
            } else {
                layer?.backgroundColor = (isHovered ? ToolAppearance.elevatedSurface : ToolAppearance.surface).cgColor
                layer?.borderColor = (selected
                    ? ToolAppearance.accent.withAlphaComponent(0.65)
                    : (isHovered ? ToolAppearance.strongLine : ToolAppearance.line)).cgColor
            }
        }
    }

    override func layout() {
        super.layout()
        if isTodayCard {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            gradientLayer.frame = bounds
            CATransaction.commit()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        installHoverTrackingArea(&tracking)
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
        editButton.animator().alphaValue = 1
        updateAppearance(selected: false)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
        editButton.animator().alphaValue = 0
        updateAppearance(selected: false)
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point), !editButton.frame.contains(point) else { return }
        if event.clickCount >= 2 {
            onEdit?()
        } else {
            onSelect?()
        }
    }

    @objc private func handleEdit() {
        onEdit?()
    }
}

/// Selectable swatch button for choosing one of the 5 countdown card themes.
final class ThemeSwatchButton: NSButton {
    let cardTheme: CountdownCardTheme
    var isChosen = false {
        didSet { needsDisplay = true }
    }

    init(theme: CountdownCardTheme, target: AnyObject?, action: Selector) {
        self.cardTheme = theme
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        title = ""
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        toolTip = theme.title
        setAccessibilityLabel(theme.title)

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: theme.symbolName, accessibilityDescription: theme.title)
        icon.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        icon.contentTintColor = theme.visualStyle.accent

        let name = NSTextField(labelWithString: theme.title)
        name.font = .systemFont(ofSize: 10, weight: .medium)
        name.alignment = .center
        name.lineBreakMode = .byTruncatingTail

        let stack = NSStackView(views: [icon, name])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -2)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        super.updateLayer()
        layer?.cornerCurve = .continuous
        layer?.cornerRadius = 10
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if isChosen {
                layer?.backgroundColor = cardTheme.visualStyle.badgeBackground.cgColor
                layer?.borderWidth = 1.5
                layer?.borderColor = cardTheme.visualStyle.accent.cgColor
            } else {
                layer?.backgroundColor = ToolAppearance.surface.cgColor
                layer?.borderWidth = 1
                layer?.borderColor = ToolAppearance.line.cgColor
            }
        }
    }
}

