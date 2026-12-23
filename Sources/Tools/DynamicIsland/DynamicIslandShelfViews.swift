import AppKit
import ImageIO
import QuartzCore
import QuickLookThumbnailing

/// Non-activating borderless floating panel used for the Dynamic Island overlay.

enum ShelfPreviewContent {
    case image(NSImage)
    case textSnippet(String)
    case icon(NSImage)
}

/// Generates and caches thumbnails (ImageIO / QuickLookThumbnailing) and text snippets for the 3x3 File Shelf.
final class ShelfPreviewProvider {
    static let shared = ShelfPreviewProvider()

    private var cache: [URL: ShelfPreviewContent] = [:]
    private var order: [URL] = []
    private var inFlight: Set<URL> = []

    func cachedContent(for url: URL) -> ShelfPreviewContent? {
        cache[url]
    }

    func preloadSynchronously(for url: URL) {
        if cache[url] != nil { return }
        switch ShelfPreviewHelper.classify(url: url) {
        case .text:
            if let snippet = ShelfPreviewHelper.readTextSnippet(from: url) {
                store(.textSnippet(snippet), for: url)
            } else {
                store(.icon(NSWorkspace.shared.icon(forFile: url.path)), for: url)
            }
        case .image:
            if let img = Self.decodeImageThumbnail(at: url, maxPixelSize: 160) {
                store(.image(img), for: url)
            } else {
                store(.icon(NSWorkspace.shared.icon(forFile: url.path)), for: url)
            }
        case .other:
            store(.icon(NSWorkspace.shared.icon(forFile: url.path)), for: url)
        }
    }

    func loadPreview(for url: URL, completion: @escaping (URL, ShelfPreviewContent) -> Void) {
        if let existing = cache[url] {
            completion(url, existing)
            return
        }

        let kind = ShelfPreviewHelper.classify(url: url)
        if kind == .text {
            let content: ShelfPreviewContent
            if let snippet = ShelfPreviewHelper.readTextSnippet(from: url) {
                content = .textSnippet(snippet)
            } else {
                content = .icon(NSWorkspace.shared.icon(forFile: url.path))
            }
            store(content, for: url)
            completion(url, content)
            return
        }

        guard !inFlight.contains(url) else { return }
        inFlight.insert(url)

        if kind == .image {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let thumb = Self.decodeImageThumbnail(at: url, maxPixelSize: 160)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.inFlight.remove(url)
                    let content: ShelfPreviewContent = thumb.map(ShelfPreviewContent.image)
                        ?? .icon(NSWorkspace.shared.icon(forFile: url.path))
                    self.store(content, for: url)
                    completion(url, content)
                }
            }
            return
        }

        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: 120, height: 96),
            scale: 2.0,
            representationTypes: .thumbnail
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] rep, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.inFlight.remove(url)
                let content: ShelfPreviewContent
                if let rep {
                    content = .image(rep.nsImage)
                } else {
                    content = .icon(NSWorkspace.shared.icon(forFile: url.path))
                }
                self.store(content, for: url)
                completion(url, content)
            }
        }
    }

    private func store(_ content: ShelfPreviewContent, for url: URL) {
        cache[url] = content
        order.removeAll { $0 == url }
        order.append(url)
        if order.count > 32, let oldest = order.first {
            order.removeFirst()
            cache.removeValue(forKey: oldest)
        }
    }

    private static func decodeImageThumbnail(at url: URL, maxPixelSize: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}

/// Image view whose intrinsic size never distorts fixed or equally-distributed grid cells.
final class FlexiblePreviewImageView: NSImageView {
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }
}

/// Shared drag source for full-size shelf cells and the collapsed shelf.
class ShelfFileDragView: NSView, NSDraggingSource {
    var fileURL: URL?
    var onSelect: (() -> Void)?
    var onOpen: (() -> Void)?
    var onDragStarted: (() -> Void)?
    var onDragEnded: (() -> Void)?

    private var mouseDownPoint: NSPoint?
    private var didStartDrag = false

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didStartDrag = false
        guard fileURL != nil else { return }
        onSelect?()
        if event.clickCount >= 2 {
            onOpen?()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let url = fileURL, !didStartDrag, let start = mouseDownPoint else {
            return
        }
        let current = convert(event.locationInWindow, from: nil)
        let dist = hypot(current.x - start.x, current.y - start.y)
        guard dist >= 4 else { return }

        didStartDrag = true
        onDragStarted?()

        let draggingItem = NSDraggingItem(pasteboardWriter: url as NSURL)
        let previewImage = NSWorkspace.shared.icon(forFile: url.path)
        previewImage.size = NSSize(width: 32, height: 32)
        draggingItem.setDraggingFrame(NSRect(x: current.x - 16, y: current.y - 16, width: 32, height: 32), contents: previewImage)
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownPoint = nil
        didStartDrag = false
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : [.copy, .move]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragEnded?()
    }
}

final class CollapsedShelfTile: ShelfFileDragView {
    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        icon.imageScaling = .scaleProportionallyDown
        title.font = .systemFont(ofSize: 9, weight: .medium)
        title.textColor = IslandColors.text
        title.alignment = .center
        title.lineBreakMode = .byTruncatingMiddle
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for view in [icon, title] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            icon.widthAnchor.constraint(equalToConstant: 17),
            icon.heightAnchor.constraint(equalToConstant: 17),
            title.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 1),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 1),
            title.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(_ url: URL) {
        fileURL = url
        let image = NSWorkspace.shared.icon(forFile: url.path)
        image.size = NSSize(width: 17, height: 17)
        icon.image = image
        title.stringValue = url.lastPathComponent
        toolTip = url.lastPathComponent
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(url.lastPathComponent)
    }
}

/// Interactive single tile inside the 3x3 File Shelf grid.
final class ShelfGridCellView: ShelfFileDragView {
    var isSelectedSlot: Bool = false

    private let previewContainer = NSView()
    private let emptyIcon = ToolAppearance.icon("plus", size: 10, tint: IslandColors.text.withAlphaComponent(0.32))
    private let previewImageView = FlexiblePreviewImageView()
    private let textPreviewBox = NSView()
    private let textSnippetLabel = NSTextField(wrappingLabelWithString: "")
    private let iconView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay

        previewContainer.translatesAutoresizingMaskIntoConstraints = false

        previewImageView.imageScaling = .scaleProportionallyUpOrDown
        previewImageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        previewImageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        previewImageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        previewImageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        previewImageView.wantsLayer = true
        previewImageView.layer?.cornerRadius = 5
        previewImageView.layer?.masksToBounds = true
        previewImageView.layer?.backgroundColor = IslandColors.shell.cgColor
        previewImageView.translatesAutoresizingMaskIntoConstraints = false

        textPreviewBox.wantsLayer = true
        textPreviewBox.layer?.cornerRadius = 5
        textPreviewBox.layer?.masksToBounds = true
        textPreviewBox.layer?.borderWidth = 0.5
        textPreviewBox.layer?.backgroundColor = IslandColors.expanded.cgColor
        textPreviewBox.layer?.borderColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        textPreviewBox.translatesAutoresizingMaskIntoConstraints = false

        textSnippetLabel.font = .monospacedSystemFont(ofSize: 6.5, weight: .regular)
        textSnippetLabel.textColor = NSColor(white: 0.84, alpha: 1.0)
        textSnippetLabel.maximumNumberOfLines = 4
        textSnippetLabel.lineBreakMode = .byWordWrapping
        textSnippetLabel.preferredMaxLayoutWidth = 60
        textSnippetLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textSnippetLabel.setContentHuggingPriority(.defaultLow, for: .vertical)
        textSnippetLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textSnippetLabel.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        textSnippetLabel.translatesAutoresizingMaskIntoConstraints = false
        textPreviewBox.addSubview(textSnippetLabel)

        iconView.translatesAutoresizingMaskIntoConstraints = false

        previewContainer.addSubview(previewImageView)
        previewContainer.addSubview(textPreviewBox)
        previewContainer.addSubview(iconView)

        nameLabel.font = .systemFont(ofSize: 9, weight: .medium)
        nameLabel.textColor = NSColor(white: 0.90, alpha: 1.0)
        nameLabel.alignment = .center
        nameLabel.lineBreakMode = .byTruncatingMiddle
        nameLabel.maximumNumberOfLines = 1
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(previewContainer)
        emptyIcon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(emptyIcon)
        NSLayoutConstraint.activate([
            emptyIcon.centerXAnchor.constraint(equalTo: centerXAnchor),
            emptyIcon.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        previewContainer.isHidden = true
        nameLabel.isHidden = true
        addSubview(nameLabel)

        NSLayoutConstraint.activate([
            previewContainer.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            previewContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            previewContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            previewContainer.bottomAnchor.constraint(equalTo: nameLabel.topAnchor, constant: -2),

            previewImageView.topAnchor.constraint(equalTo: previewContainer.topAnchor),
            previewImageView.bottomAnchor.constraint(equalTo: previewContainer.bottomAnchor),
            previewImageView.leadingAnchor.constraint(equalTo: previewContainer.leadingAnchor),
            previewImageView.trailingAnchor.constraint(equalTo: previewContainer.trailingAnchor),

            textPreviewBox.topAnchor.constraint(equalTo: previewContainer.topAnchor),
            textPreviewBox.bottomAnchor.constraint(equalTo: previewContainer.bottomAnchor),
            textPreviewBox.leadingAnchor.constraint(equalTo: previewContainer.leadingAnchor),
            textPreviewBox.trailingAnchor.constraint(equalTo: previewContainer.trailingAnchor),

            textSnippetLabel.topAnchor.constraint(equalTo: textPreviewBox.topAnchor, constant: 2),
            textSnippetLabel.leadingAnchor.constraint(equalTo: textPreviewBox.leadingAnchor, constant: 4),
            textSnippetLabel.trailingAnchor.constraint(equalTo: textPreviewBox.trailingAnchor, constant: -4),
            textSnippetLabel.bottomAnchor.constraint(lessThanOrEqualTo: textPreviewBox.bottomAnchor, constant: -2),

            iconView.centerXAnchor.constraint(equalTo: previewContainer.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: previewContainer.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),

            nameLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            nameLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            nameLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
            nameLabel.heightAnchor.constraint(equalToConstant: 12)
        ])

        configure(with: nil, isSelected: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.masksToBounds = true
        layer?.cornerRadius = 9
        if fileURL == nil {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.045).cgColor
            layer?.borderWidth = 0.75
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        } else if isSelectedSlot {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.22).cgColor
            layer?.borderWidth = 1.4
            layer?.borderColor = NSColor.controlAccentColor.cgColor
        } else {
            layer?.backgroundColor = IslandColors.shell.cgColor
            layer?.borderWidth = 0.75
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        }
    }

    func configure(with url: URL?, isSelected: Bool) {
        let urlChanged = (self.fileURL != url)
        self.fileURL = url
        self.isSelectedSlot = url != nil && isSelected
        emptyIcon.isHidden = url != nil

        if urlChanged {
            if let url {
                previewContainer.isHidden = false
                nameLabel.isHidden = false
                nameLabel.stringValue = url.lastPathComponent
                toolTip = url.path

                if let cached = ShelfPreviewProvider.shared.cachedContent(for: url) {
                    applyPreviewContent(cached)
                } else {
                    let fallback = NSWorkspace.shared.icon(forFile: url.path)
                    fallback.size = NSSize(width: 24, height: 24)
                    applyPreviewContent(.icon(fallback))

                    ShelfPreviewProvider.shared.loadPreview(for: url) { [weak self] loadedURL, content in
                        guard let self, self.fileURL == loadedURL else { return }
                        self.applyPreviewContent(content)
                    }
                }
            } else {
                previewContainer.isHidden = true
                nameLabel.isHidden = true
                previewImageView.image = nil
                textSnippetLabel.stringValue = ""
                iconView.image = nil
                nameLabel.stringValue = ""
                toolTip = nil
            }
        }

        needsDisplay = true
        layer?.setNeedsDisplay()
    }

    private func applyPreviewContent(_ content: ShelfPreviewContent) {
        previewImageView.isHidden = true
        textPreviewBox.isHidden = true
        iconView.isHidden = true

        switch content {
        case .image(let image):
            previewImageView.image = image
            previewImageView.isHidden = false
        case .textSnippet(let snippet):
            textSnippetLabel.stringValue = snippet
            textPreviewBox.isHidden = false
        case .icon(let icon):
            icon.size = NSSize(width: 24, height: 24)
            iconView.image = icon
            iconView.isHidden = false
        }
    }


}

/// Persistent theme card rendered directly beneath the collapsed Dynamic Island when a user countdown reaches 0 days.
