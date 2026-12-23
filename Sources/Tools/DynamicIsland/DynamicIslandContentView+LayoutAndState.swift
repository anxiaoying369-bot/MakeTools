import AppKit
import QuartzCore

extension DynamicIslandContentView {
    // MARK: - Dynamic Asymmetric Bento Adaptation

    func bentoViews(for manager: DynamicIslandManager) -> [IslandCardView] {
        let active = Set(manager.activeExpandedCards)
        var views: [IslandCardView] = []
        if active.contains(.performance) { views.append(systemCard) }
        if active.contains(.focus) { views.append(timerCard) }
        if active.contains(.audio) { views.append(audioCard) }
        if active.contains(.shelf) { views.append(shelfCard) }
        if active.contains(.calendar) { views.append(calendarCard) }
        let hasQuickTools = active.contains(.lanTransfer) || active.contains(.shortcutCommands)
            || active.contains(.serverConnections) || active.contains(.bookmarks)
        if hasQuickTools { views.append(quickToolsCard) }
        return views
    }

    func bentoVisibleCardCount(for manager: DynamicIslandManager) -> Int {
        bentoViews(for: manager).count
    }

    func rebuildExpandedLayoutIfNeeded() {
        guard let manager else { return }
        let layout = manager.expandedLayout
        let cards = manager.activeExpandedCards
        let isBento = layout == .bento
        let hideFooter = isBento || !manager.isFeatureEnabled(.clipboardHistory)
        if footerRow.isHidden != hideFooter {
            footerRow.isHidden = hideFooter
            footerDivider.isHidden = hideFooter
            if hideFooter { dismissTrackedMenu() }
        }
        topClipboardPill?.isHidden = !manager.isFeatureEnabled(.clipboardHistory)
        guard lastExpandedLayout != layout || lastExpandedCards != cards else { return }
        dismissTrackedMenu()
        lastExpandedLayout = layout
        lastExpandedCards = cards

        // Show 1 crisp row of 3 files in compact Bento mode, full 3x3 grid in tall shelf layouts
        for (rowIndex, rowStack) in shelfRowStacks.enumerated() {
            rowStack.isHidden = isBento && rowIndex > 0
        }

        NSLayoutConstraint.deactivate(bentoConstraints)
        bentoConstraints.removeAll()
        for stack in [expandedBody, bentoHost] + bentoStacks {
            for view in stack.arrangedSubviews {
                stack.removeArrangedSubview(view)
                view.removeFromSuperview()
            }
        }
        bentoStacks.removeAll()

        expandedBody.isHidden = cards.isEmpty
        toolNavigator.isHidden = true
        guard !cards.isEmpty else { return }

        let metrics = IslandExpandedLayout.self
        if isBento {
            let views = bentoViews(for: manager)
            expandedBody.isHidden = views.isEmpty
            guard !views.isEmpty else { return }
            expandedBody.addArrangedSubview(expandedScroll)
            bentoConstraints.append(expandedScroll.heightAnchor.constraint(equalTo: expandedBody.heightAnchor))
            bentoHost.distribution = .fill
            bentoHost.spacing = metrics.bentoSpacing
            for start in stride(from: 0, to: views.count, by: 3) {
                let rowViews = Array(views[start..<min(start + 3, views.count)])
                let row = NSStackView()
                row.orientation = .horizontal
                row.alignment = .top
                row.distribution = .fillEqually
                row.spacing = metrics.bentoSpacing
                row.translatesAutoresizingMaskIntoConstraints = false
                bentoStacks.append(row)
                bentoHost.addArrangedSubview(row)
                bentoConstraints.append(row.widthAnchor.constraint(equalTo: bentoHost.widthAnchor))
                bentoConstraints.append(row.heightAnchor.constraint(equalToConstant: metrics.bentoCardHeight))
                for view in rowViews {
                    view.translatesAutoresizingMaskIntoConstraints = false
                    row.addArrangedSubview(view)
                    bentoConstraints.append(view.heightAnchor.constraint(equalToConstant: metrics.bentoCardHeight))
                }
            }
            NSLayoutConstraint.activate(bentoConstraints)
            expandedScroll.contentView.scroll(to: .zero)
            expandedScroll.reflectScrolledClipView(expandedScroll.contentView)
            return
        }

        let hasShelf = cards.contains(.shelf)
        let compactCards = cards.filter { $0 != .shelf }
        let shelfAlongsideTools = layout != .grid && hasShelf && !compactCards.isEmpty
        toolNavigator.isHidden = (shelfAlongsideTools ? compactCards : cards).count < 2
        shelfCard.translatesAutoresizingMaskIntoConstraints = false
        if shelfAlongsideTools && layout == .shelfLeft { expandedBody.addArrangedSubview(shelfCard) }
        expandedBody.addArrangedSubview(expandedScroll)
        bentoConstraints.append(expandedScroll.heightAnchor.constraint(equalTo: expandedBody.heightAnchor))
        if shelfAlongsideTools {
            if layout == .shelfRight { expandedBody.addArrangedSubview(shelfCard) }
            bentoConstraints.append(shelfCard.heightAnchor.constraint(equalTo: expandedBody.heightAnchor))
            bentoHost.distribution = .fillEqually
            bentoHost.spacing = metrics.compactSpacing
            let contentHeight = layout.bodySize(cardCount: cards.count, hasShelf: true).height
            bentoConstraints.append(bentoHost.heightAnchor.constraint(equalToConstant: contentHeight))
            for card in compactCards {
                addCard(card, to: bentoHost)
            }
        } else {
            bentoHost.distribution = .fill
            bentoHost.spacing = metrics.spacing
            for rowCards in layout.gridRows(for: cards) {
                let row = NSStackView()
                row.alignment = .top
                row.distribution = .fillEqually
                row.spacing = metrics.spacing
                row.translatesAutoresizingMaskIntoConstraints = false
                bentoStacks.append(row)
                bentoHost.addArrangedSubview(row)
                bentoConstraints.append(row.widthAnchor.constraint(equalTo: bentoHost.widthAnchor))
                for card in rowCards {
                    addCard(card, to: row, height: card == .shelf ? metrics.shelfHeight : metrics.cardHeight)
                }
                let height = rowCards.contains(.shelf) ? metrics.shelfHeight : metrics.cardHeight
                bentoConstraints.append(row.heightAnchor.constraint(equalToConstant: height))
            }
        }
        NSLayoutConstraint.activate(bentoConstraints)
        expandedScroll.contentView.scroll(to: .zero)
        expandedScroll.reflectScrolledClipView(expandedScroll.contentView)
    }

    @objc func showToolNavigator(_ sender: NSButton) {
        guard trackedMenu == nil, sender.window != nil else { return }
        let menu = NSMenu()
        for card in lastExpandedCards where cardView(for: card).isDescendant(of: bentoHost) {
            let item = NSMenuItem(title: card.title, action: #selector(revealTool(_:)), keyEquivalent: "")
            item.representedObject = card.rawValue
            item.target = self
            menu.addItem(item)
        }
        trackMenu(menu, from: sender)
    }

    @objc func revealTool(_ sender: NSMenuItem) {
        guard let identifier = sender.representedObject as? String,
              let card = IslandExpandedCard(rawValue: identifier) else { return }
        let view = cardView(for: card)
        guard view.isDescendant(of: bentoHost) else { return }
        let y = expandedDocument.convert(view.bounds, from: view).minY
        let clip = expandedScroll.contentView
        let maxY = max(0, expandedDocument.bounds.maxY - clip.bounds.height)
        clip.scroll(to: NSPoint(x: 0, y: min(y, maxY)))
        expandedScroll.reflectScrolledClipView(clip)
    }

    func cardView(for card: IslandExpandedCard) -> IslandCardView {
        switch card {
        case .performance: return systemCard
        case .audio: return audioCard
        case .focus: return timerCard
        case .shelf: return shelfCard
        case .calendar: return calendarCard
        case .bookmarks: return bookmarkCard
        case .lanTransfer: return lanTransferCard
        case .shortcutCommands: return shortcutCard
        case .serverConnections: return serverConnectionsCard
        }
    }

    func addCard(_ card: IslandExpandedCard, to stack: NSStackView, height: CGFloat? = nil) {
        let view = cardView(for: card)
        view.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(view)
        if stack.orientation == .vertical {
            bentoConstraints.append(view.widthAnchor.constraint(equalTo: stack.widthAnchor))
        }
        if let height {
            bentoConstraints.append(view.heightAnchor.constraint(equalToConstant: height))
        }
    }

    // MARK: - Layout & Geometry

    public override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let activePillRect = effectivePillRect()
        contentContainer.frame = activePillRect
        updateCountdownCardFrame()
        updateShelfFrame()
        updateTrackingAreas()
        updateShapeLayer(for: activePillRect, geometry: currentGeometry, animated: false)
        CATransaction.commit()
    }

    func applyMaterial(_ value: DynamicIslandMaterial) {
        usesGlass = value.usesBackdrop && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        palette = IslandMaterialPalette(material: value, translucent: usesGlass)
        glass.isHidden = !usesGlass
        for card in IslandExpandedCard.allCases { cardView(for: card).palette = palette }
        quickToolsCard.palette = palette
        collapsedCountdownCard.applyMaterial(palette)
        collapsedShelf.layer?.backgroundColor = (usesGlass ? palette.expanded.blended(withFraction: 0.62, of: IslandColors.shell) ?? IslandColors.shell : palette.expanded).cgColor
        collapsedShelf.layer?.borderColor = palette.stroke.cgColor
        updateShapeLayer(for: effectivePillRect(), geometry: currentGeometry, animated: false)
    }

    func effectivePillRect() -> NSRect { centeredRect(currentGeometry.pillRect) }

    func centeredRect(_ target: NSRect) -> NSRect {
        guard bounds.width > 1, bounds.height > 1 else { return target }
        let geometryWidth = max(
            currentGeometry.pillRect.width,
            currentGeometry.collapsedCountdownCardRect?.width ?? 0,
            currentGeometry.collapsedShelfRect?.width ?? 0
        )
        let inset = (currentGeometry.panelFrame.width - geometryWidth) / 2
        let width = min(target.width, max(1, bounds.width - 2 * inset))
        let topInset = currentGeometry.panelFrame.height - target.maxY
        let top = max(bounds.minY, bounds.maxY - topInset)
        let height = min(target.height, top - bounds.minY)
        return NSRect(x: bounds.midX - width / 2, y: top - height, width: width, height: height)
    }


    public func applyGeometry(_ geometry: IslandGeometry, animated: Bool) {
        currentGeometry = geometry
        hudTopConstraint?.constant = geometry.hudContentTopInset
        expandedContainer.edgeInsets = NSEdgeInsets(
            top: 12 + geometry.expandedContentTopInset,
            left: 16,
            bottom: 12,
            right: 16
        )
        let hasNotchGap = geometry.notchReservedWidth > 0
        collapsedNotchGapWidthConstraint?.constant = geometry.notchReservedWidth
        collapsedNotchGapView.isHidden = !hasNotchGap
        collapsedEqualWingsConstraint?.isActive = hasNotchGap
        collapsedBar.spacing = hasNotchGap ? 0 : 6
        updateCollapsedBarContent()
        needsLayout = true
        updateTrackingAreas()

        if animated {
            updateShapeLayer(for: geometry.pillRect, geometry: geometry, animated: true)
        } else {
            pillShapeLayer.removeAnimation(forKey: "geometry")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            contentContainer.frame = geometry.pillRect
            updateCountdownCardFrame()
            updateShelfFrame()
            updateShapeLayer(for: geometry.pillRect, geometry: geometry, animated: false)
            CATransaction.commit()
        }
    }

    func updateGlass(in rect: NSRect, geometry: IslandGeometry) {
        glass.frame = rect
        guard rect.width > 0, rect.height > 0 else { return }
        let shape = GlassShape(size: rect.size, cornerRadius: geometry.cornerRadius,
                               earRadius: geometry.earRadius, isTopAttached: geometry.isTopAttached)
        guard shape != glassShape else { return }
        glassShape = shape
        let path = Self.makeIslandPath(pillRect: NSRect(origin: .zero, size: shape.size),
                                       cornerRadius: shape.cornerRadius, earRadius: shape.earRadius,
                                       isTopAttached: shape.isTopAttached)
        glass.maskImage = NSImage(size: shape.size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(path)
            context.fillPath()
            return true
        }
    }

    func updateShapeLayer(for rect: NSRect, geometry: IslandGeometry, animated: Bool) {
        let path = Self.makeIslandPath(
            pillRect: rect,
            cornerRadius: geometry.cornerRadius,
            earRadius: geometry.earRadius,
            isTopAttached: geometry.isTopAttached
        )
        let isExpanded = (manager?.state == .expanded)
        let shellColor = (isExpanded ? palette.expanded : palette.shell).cgColor
        if usesGlass { updateGlass(in: rect, geometry: geometry) }
        if !isDragHighlighted { pillShapeLayer.strokeColor = palette.stroke.cgColor }
        let targetShadowRadius: CGFloat = isExpanded ? 18 : 5
        let targetShadowOpacity: Float = isExpanded ? 0.43 : 0.27

        if animated {
            let presentation = pillShapeLayer.presentation() ?? pillShapeLayer
            let transitions: [(String, Any?, Any)] = [
                ("path", presentation.path, path),
                ("fillColor", presentation.fillColor, shellColor),
                ("shadowPath", presentation.shadowPath, path),
                ("shadowRadius", presentation.shadowRadius, targetShadowRadius),
                ("shadowOpacity", presentation.shadowOpacity, targetShadowOpacity)
            ]
            let group = CAAnimationGroup()
            group.animations = transitions.map { property, start, end in
                let animation = CABasicAnimation(keyPath: property)
                animation.fromValue = start
                animation.toValue = end
                animation.duration = 0.26
                return animation
            }
            group.duration = 0.26
            group.timingFunction = ToolAppearance.timing
            pillShapeLayer.add(group, forKey: "geometry")
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pillShapeLayer.path = path
        pillShapeLayer.fillColor = shellColor
        pillShapeLayer.shadowPath = path
        pillShapeLayer.shadowRadius = targetShadowRadius
        pillShapeLayer.shadowOpacity = targetShadowOpacity
        CATransaction.commit()
    }

    static func makeIslandPath(
        pillRect: NSRect,
        cornerRadius: CGFloat,
        earRadius: CGFloat,
        isTopAttached: Bool
    ) -> CGPath {
        guard pillRect.width > 4, pillRect.height > 4 else {
            return CGPath(rect: pillRect, transform: nil)
        }

        let r = min(cornerRadius, min(pillRect.width / 2.0, pillRect.height / 2.0))
        let x0 = pillRect.minX
        let x1 = pillRect.maxX
        let y0 = pillRect.minY
        let y1 = pillRect.maxY
        let ear = min(earRadius, max(0, pillRect.height - r))
        let topInset = isTopAttached ? -ear : r
        let sideInset = isTopAttached ? ear : r

        // Keep the same segments in each display style so Core Animation can interpolate the paths.
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x0 + topInset, y: y1))
        path.addQuadCurve(to: CGPoint(x: x0, y: y1 - sideInset), control: CGPoint(x: x0, y: y1))
        path.addLine(to: CGPoint(x: x0, y: y0 + r))
        path.addQuadCurve(to: CGPoint(x: x0 + r, y: y0), control: CGPoint(x: x0, y: y0))
        path.addLine(to: CGPoint(x: x1 - r, y: y0))
        path.addQuadCurve(to: CGPoint(x: x1, y: y0 + r), control: CGPoint(x: x1, y: y0))
        path.addLine(to: CGPoint(x: x1, y: y1 - sideInset))
        path.addQuadCurve(to: CGPoint(x: x1 - topInset, y: y1), control: CGPoint(x: x1, y: y1))
        path.closeSubpath()
        return path
    }

    public func applyState(_ state: DynamicIslandState, animated: Bool = false) {
        let showedServerConnections = displayedState == .expanded && lastExpandedCards.contains(.serverConnections)
        rebuildExpandedLayoutIfNeeded()
        if state == .expanded, lastExpandedCards.contains(.serverConnections), !showedServerConnections {
            reloadServerConnections()
        }
        if state != .expanded {
            dismissTrackedMenu()
            if shelfFolderPath.currentEditor() != nil {
                window?.makeFirstResponder(nil)
                window?.resignKey()
            }
        }

        let activeView: NSView
        let previousState = displayedState
        displayedState = state
        switch state {
        case .collapsed:
            activeView = collapsedBar
        case .hud(let title, let detail, let symbolName, let progress):
            activeView = hudContainer
            hudIconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title)
            hudTitleLabel.stringValue = title
            if let progress {
                hudDetailLabel.isHidden = true
                hudProgressBar.isHidden = false
                hudProgressBar.progress = progress
            } else {
                hudProgressBar.isHidden = true
                hudDetailLabel.stringValue = detail
                hudDetailLabel.isHidden = detail.isEmpty
            }
        case .expanded:
            activeView = expandedContainer
        }

        if contentContainer.subviews.count != 1 || contentContainer.subviews.first !== activeView {
            for sub in contentContainer.subviews {
                sub.removeFromSuperview()
            }
            contentContainer.addSubview(activeView)
            NSLayoutConstraint.activate([
                activeView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
                activeView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
                activeView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
                activeView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor)
            ])
        }
        if animated && previousState != state {
            ToolAppearance.reveal(activeView, from: 0.30, duration: 0.24)
        } else if !animated {
            activeView.layer?.removeAnimation(forKey: "reveal")
        }
        refreshTelemetry()
    }

    public func setExternalDropHighlight(_ active: Bool) {
        isDragHighlighted = active
        shelfCard.isDropHighlighted = active
        pillShapeLayer.lineWidth = active ? 1.5 : 0.75
        pillShapeLayer.strokeColor = active ? IslandColors.accent.cgColor : palette.stroke.cgColor
    }

}
