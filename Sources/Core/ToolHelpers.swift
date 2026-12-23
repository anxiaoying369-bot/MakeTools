import AppKit

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class FloatingToolPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    convenience init(
        title: String,
        size: NSSize,
        minSize: NSSize? = nil,
        styleMask: NSWindow.StyleMask = [.titled, .closable, .nonactivatingPanel],
        collectionBehavior: NSWindow.CollectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary],
        titlebarAppearsTransparent: Bool = false,
        sharingType: NSWindow.SharingType = .readOnly
    ) {
        self.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )
        self.title = title
        self.titlebarAppearsTransparent = titlebarAppearsTransparent
        backgroundColor = ToolAppearance.canvas
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .floating
        self.collectionBehavior = collectionBehavior
        self.sharingType = sharingType
        if let minSize {
            self.contentMinSize = minSize
        }
    }
}

extension NSAppearance {
    var isDark: Bool {
        bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}

extension NSColor {
    convenience init(srgbHex hex: Int, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255,
            alpha: alpha
        )
    }
}

extension NSStackView {
    func removeAllArrangedSubviews() {
        for subview in arrangedSubviews {
            removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }
    }
}

extension NSView {
    func installHoverTrackingArea(_ storage: inout NSTrackingArea?, activeAlways: Bool = false) {
        if let existing = storage {
            removeTrackingArea(existing)
        }
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .inVisibleRect]
        options.insert(activeAlways ? .activeAlways : .activeInKeyWindow)
        let area = NSTrackingArea(rect: .zero, options: options, owner: self, userInfo: nil)
        addTrackingArea(area)
        storage = area
    }
}

extension NSWindow {
    enum AnchorAlignment {
        case centered
        case trailing
    }

    func positionBelow(
        _ parent: NSWindow,
        anchor: NSView? = nil,
        alignment: AnchorAlignment = .centered,
        inset: CGFloat = 10,
        verticalGap: CGFloat = 8
    ) {
        let anchorRect: NSRect
        if let anchor {
            anchorRect = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        } else {
            anchorRect = parent.frame
        }
        let visible = parent.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? anchorRect
        let targetX: CGFloat = switch alignment {
        case .centered:
            anchorRect.midX - frame.width / 2
        case .trailing:
            anchorRect.maxX - frame.width
        }
        let minX = visible.minX + inset
        let maxX = max(minX, visible.maxX - frame.width - inset)
        let minY = visible.minY + frame.height + inset
        let maxY = max(minY, visible.maxY - inset)
        let x = min(max(targetX, minX), maxX)
        let y = min(max(anchorRect.minY - verticalGap, minY), maxY)
        setFrameTopLeftPoint(NSPoint(x: x, y: y))
    }
}

extension ToolAppearance {
    static func button(
        _ title: String,
        symbol: String? = nil,
        primary: Bool = false,
        target: AnyObject?,
        action: Selector
    ) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        if primary {
            configurePrimary(button, symbol: symbol)
        } else if let symbol {
            configure(button, symbol: symbol)
        } else {
            button.bezelStyle = .rounded
            button.font = .systemFont(ofSize: 12.5, weight: .medium)
        }
        return button
    }

    static func spacer(_ orientation: NSLayoutConstraint.Orientation = .horizontal) -> NSView {
        let view = NSView()
        view.setContentHuggingPriority(.defaultLow - 1, for: orientation)
        view.setContentCompressionResistancePriority(.defaultLow, for: orientation)
        return view
    }

    static func stack(
        _ views: [NSView],
        orientation: NSUserInterfaceLayoutOrientation,
        alignment: NSLayoutConstraint.Attribute? = nil,
        spacing: CGFloat = 8,
        fillCrossAxis: Bool = false
    ) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = orientation
        stack.alignment = alignment ?? (orientation == .horizontal ? .centerY : .leading)
        stack.spacing = spacing
        if fillCrossAxis {
            for view in views {
                if orientation == .vertical {
                    view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
                } else {
                    view.heightAnchor.constraint(equalTo: stack.heightAnchor).isActive = true
                }
            }
        }
        return stack
    }

    static func scrollableContainer(
        _ content: NSView,
        insets: NSEdgeInsets = NSEdgeInsets(top: 34, left: 32, bottom: 28, right: 32)
    ) -> NSScrollView {
        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(content)

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.documentView = document
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            content.topAnchor.constraint(equalTo: document.topAnchor, constant: insets.top),
            content.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: insets.left),
            content.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -insets.right),
            content.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -insets.bottom)
        ])
        return scrollView
    }

    static func titledSection(
        title: String,
        symbol: String,
        views: [NSView],
        fill: NSColor = surface,
        inset: CGFloat = 18,
        spacing: CGFloat = 12
    ) -> NSView {
        let heading = sectionTitle(title, symbol: symbol)
        let stack = self.stack([heading] + views, orientation: .vertical, alignment: .leading, spacing: spacing)
        heading.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        for view in views where !(view is NSButton) {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        return section(stack, fill: fill, inset: inset)
    }

    static func confirmDestructive(
        in window: NSWindow,
        title: String,
        message: String? = nil,
        confirmTitle: String,
        cancelTitle: String = L10n.text("passwords.cancel", "取消"),
        style: NSAlert.Style = .warning,
        onConfirm: @escaping () -> Void
    ) {
        let alert = NSAlert()
        alert.alertStyle = style
        alert.messageText = title
        if let message {
            alert.informativeText = message
        }
        let cancel = alert.addButton(withTitle: cancelTitle)
        cancel.keyEquivalent = "\r"
        let confirm = alert.addButton(withTitle: confirmTitle)
        confirm.keyEquivalent = ""
        confirm.hasDestructiveAction = true
        alert.beginSheetModal(for: window) { response in
            if response == .alertSecondButtonReturn {
                onConfirm()
            }
        }
    }
}
