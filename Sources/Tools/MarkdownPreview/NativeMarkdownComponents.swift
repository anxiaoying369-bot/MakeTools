import AppKit
import Foundation

func selectedPlainText(from textView: NSTextView) -> String {
    let ns = textView.string as NSString
    let parts: [String] = textView.selectedRanges.compactMap { value in
        let range = value.rangeValue
        guard range.length > 0, NSMaxRange(range) <= ns.length else {
            return nil
        }
        return ns.substring(with: range)
    }
    return parts.joined(separator: "\n")
}


final class DynamicColorView: NSView {
    private let fillColor: NSColor

    init(fillColor: NSColor) {
        self.fillColor = fillColor
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = fillColor.cgColor
        }
    }
}

final class CardContainerView: NSView {
    private let fillColor: NSColor
    private let borderColor: NSColor
    private let cornerRadius: CGFloat

    init(fillColor: NSColor, borderColor: NSColor = .separatorColor, cornerRadius: CGFloat = 12) {
        self.fillColor = fillColor
        self.borderColor = borderColor
        self.cornerRadius = cornerRadius
        super.init(frame: .zero)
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
        layer?.cornerRadius = cornerRadius
        layer?.borderWidth = 1
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = fillColor.cgColor
            layer?.borderColor = borderColor.cgColor
        }
    }
}

final class CodeBlockScrollView: NSScrollView {
    private let minimumContentWidth: CGFloat
    private let fixedContentHeight: CGFloat

    init(minimumContentWidth: CGFloat, fixedContentHeight: CGFloat) {
        self.minimumContentWidth = minimumContentWidth
        self.fixedContentHeight = fixedContentHeight
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let width = max(contentSize.width, minimumContentWidth)
        let targetFrame = NSRect(x: 0, y: 0, width: width, height: fixedContentHeight)
        if let docView = documentView, docView.frame != targetFrame {
            docView.frame = targetFrame
        }
    }
}

class SelectableTextView: NSTextView {
    var onNonEmptySelection: ((NSTextView) -> Void)?

    override func copy(_ sender: Any?) {
        let text = selectedPlainText(from: self)
        if !text.isEmpty {
            ClipboardHelper.copyText(text)
            return
        }
        super.copy(sender)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting(.capsLock)
        if flags == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "c":
                let text = selectedPlainText(from: self)
                if !text.isEmpty {
                    ClipboardHelper.copyText(text)
                    return true
                }
                return false
            case "a":
                selectAll(nil)
                return true
            default:
                break
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func setSelectedRanges(
        _ ranges: [NSValue],
        affinity: NSSelectionAffinity,
        stillSelecting stillSelectingFlag: Bool
    ) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        if ranges.contains(where: { $0.rangeValue.length > 0 }) {
            onNonEmptySelection?(self)
        }
    }
}

final class AutoSizingTextView: SelectableTextView, NSTextViewDelegate {
    var onLinkClicked: ((URL) -> Void)?

    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        commonInit()
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        isEditable = false
        isSelectable = true
        drawsBackground = false
        isVerticallyResizable = false
        isHorizontallyResizable = false
        autoresizingMask = [.width]
        textContainerInset = .zero
        textContainer?.lineFragmentPadding = 0
        textContainer?.widthTracksTextView = true
        textContainer?.heightTracksTextView = false
        delegate = self
    }

    override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = abs(bounds.width - newSize.width) > 0.5
        super.setFrameSize(newSize)
        if widthChanged {
            invalidateIntrinsicContentSize()
        }
    }

    override func layout() {
        super.layout()
        if bounds.width > 0,
           let tc = textContainer,
           abs(tc.containerSize.width - bounds.width) > 0.5 {
            tc.containerSize = NSSize(width: bounds.width, height: CGFloat.greatestFiniteMagnitude)
            invalidateIntrinsicContentSize()
        }
    }

    override var intrinsicContentSize: NSSize {
        guard let layoutManager, let textContainer else {
            return super.intrinsicContentSize
        }
        if bounds.width > 0 {
            textContainer.containerSize = NSSize(width: bounds.width, height: CGFloat.greatestFiniteMagnitude)
        }
        layoutManager.ensureLayout(for: textContainer)
        let rect = layoutManager.usedRect(for: textContainer)
        return NSSize(width: NSView.noIntrinsicMetric, height: max(18, ceil(rect.height) + 4))
    }

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        if let url = link as? URL {
            onLinkClicked?(url)
            return true
        }
        if let str = link as? String, let url = URL(string: str) {
            onLinkClicked?(url)
            return true
        }
        return false
    }
}

final class CodeCopyButton: NSButton {
    let rawCode: String

    init(code: String, target: AnyObject?, action: Selector?) {
        self.rawCode = code
        super.init(frame: .zero)
        self.title = L10n.text("island.copy", "复制")
        self.controlSize = .small
        ToolAppearance.configureCopy(self, symbol: "doc.on.doc")
        self.target = target
        self.action = action
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

