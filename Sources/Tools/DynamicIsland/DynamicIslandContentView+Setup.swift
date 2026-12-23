import AppKit
import QuartzCore

extension DynamicIslandContentView {
    // MARK: - Setup

    func setupView() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.masksToBounds = false

        pillShapeLayer.fillColor = IslandColors.shell.cgColor
        pillShapeLayer.strokeColor = Self.outline
        pillShapeLayer.lineWidth = 0.9
        pillShapeLayer.shadowColor = NSColor.black.cgColor
        pillShapeLayer.shadowOffset = CGSize(width: 0, height: -6)
        pillShapeLayer.shadowRadius = 12
        pillShapeLayer.shadowOpacity = 0.36
        glass.material = .hudWindow
        glass.appearance = NSAppearance(named: .darkAqua)
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.isHidden = true
        glass.wantsLayer = true
        addSubview(glass)
        glass.layer?.zPosition = -1
        layer?.addSublayer(pillShapeLayer)

        contentContainer.wantsLayer = true
        contentContainer.layer?.backgroundColor = NSColor.clear.cgColor
        addSubview(contentContainer)

        collapsedCountdownCard.isHidden = true
        collapsedCountdownCard.onOpen = { [weak self] in self?.handleOpenTodayCountdown() }
        collapsedCountdownCard.onNext = { [weak self] in self?.advanceTodayCountdown() }
        collapsedCountdownCard.onDismiss = { [weak self] in self?.dismissCurrentTodayCountdown() }
        addSubview(collapsedCountdownCard)

        collapsedShelf.orientation = .horizontal
        collapsedShelf.alignment = .centerY
        collapsedShelf.distribution = .fillEqually
        collapsedShelf.spacing = 3
        collapsedShelf.setAccessibilityLabel(L10n.text("island.shelf", "暂存架"))
        collapsedShelf.edgeInsets = NSEdgeInsets(top: 4, left: 6, bottom: 4, right: 6)
        collapsedShelf.wantsLayer = true
        collapsedShelf.layer?.cornerCurve = .continuous
        collapsedShelf.layer?.cornerRadius = 12
        collapsedShelf.layer?.borderWidth = 0.75
        collapsedShelf.isHidden = true
        addSubview(collapsedShelf)

        setupCollapsedBar()
        setupHUDBar()
        setupExpandedContainer()
        applyMaterial(manager?.material ?? .midnight)

        applyState(.collapsed)
        applyGeometry(currentGeometry, animated: false)
    }

    func setupCollapsedBar() {
        collapsedBar.orientation = .horizontal
        collapsedBar.alignment = .centerY
        collapsedBar.spacing = 6
        collapsedBar.edgeInsets = NSEdgeInsets(top: 0, left: 13, bottom: 0, right: 13)
        collapsedBar.translatesAutoresizingMaskIntoConstraints = false

        collapsedDot.wantsLayer = true
        collapsedDot.layer?.cornerRadius = 3.5
        collapsedDot.layer?.backgroundColor = IslandColors.accent.cgColor
        collapsedDot.layer?.shadowColor = IslandColors.accent.cgColor
        collapsedDot.layer?.shadowRadius = 4
        collapsedDot.layer?.shadowOpacity = 0.85
        collapsedDot.layer?.shadowOffset = .zero
        collapsedDot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            collapsedDot.widthAnchor.constraint(equalToConstant: 7),
            collapsedDot.heightAnchor.constraint(equalToConstant: 7)
        ])

        collapsedNotchBrandBadge.wantsLayer = true
        collapsedNotchBrandBadge.layer?.cornerCurve = .continuous
        collapsedNotchBrandBadge.layer?.cornerRadius = 5
        collapsedNotchBrandBadge.layer?.backgroundColor = IslandColors.accent.withAlphaComponent(0.20).cgColor
        collapsedNotchBrandBadge.layer?.borderWidth = 0.75
        collapsedNotchBrandBadge.layer?.borderColor = IslandColors.accent.withAlphaComponent(0.45).cgColor
        collapsedNotchBrandBadge.translatesAutoresizingMaskIntoConstraints = false
        collapsedNotchBrandBadge.isHidden = true
        let notchSymbol = NSImageView()
        notchSymbol.image = NSImage(systemSymbolName: "gearshape.2.fill", accessibilityDescription: nil)
        notchSymbol.symbolConfiguration = .init(pointSize: 9.5, weight: .semibold)
        notchSymbol.contentTintColor = IslandColors.accent
        notchSymbol.translatesAutoresizingMaskIntoConstraints = false
        collapsedNotchBrandBadge.addSubview(notchSymbol)
        NSLayoutConstraint.activate([
            collapsedNotchBrandBadge.widthAnchor.constraint(equalToConstant: 18),
            collapsedNotchBrandBadge.heightAnchor.constraint(equalToConstant: 18),
            notchSymbol.centerXAnchor.constraint(equalTo: collapsedNotchBrandBadge.centerXAnchor),
            notchSymbol.centerYAnchor.constraint(equalTo: collapsedNotchBrandBadge.centerYAnchor)
        ])

        collapsedTitleLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        collapsedTitleLabel.textColor = .white
        collapsedTitleLabel.lineBreakMode = .byTruncatingTail
        collapsedTitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        collapsedLeftSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        collapsedLeftSpacer.setContentCompressionResistancePriority(.fittingSizeCompression, for: .horizontal)

        leftWingContainer.orientation = .horizontal
        leftWingContainer.alignment = .centerY
        leftWingContainer.spacing = 6
        leftWingContainer.translatesAutoresizingMaskIntoConstraints = false
        leftWingContainer.addArrangedSubview(collapsedNotchBrandBadge)
        leftWingContainer.addArrangedSubview(collapsedDot)
        leftWingContainer.addArrangedSubview(collapsedTitleLabel)
        leftWingContainer.addArrangedSubview(collapsedLeftSpacer)

        collapsedNotchGapView.wantsLayer = false
        collapsedNotchGapView.translatesAutoresizingMaskIntoConstraints = false
        let gapWidthConstraint = collapsedNotchGapView.widthAnchor.constraint(equalToConstant: 0)
        gapWidthConstraint.isActive = true
        collapsedNotchGapWidthConstraint = gapWidthConstraint
        collapsedNotchGapView.isHidden = true

        collapsedRightSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        collapsedRightSpacer.setContentCompressionResistancePriority(.fittingSizeCompression, for: .horizontal)

        collapsedRightDot.wantsLayer = true
        collapsedRightDot.layer?.cornerRadius = 3.5
        collapsedRightDot.layer?.backgroundColor = NSColor(srgbRed: 1.0, green: 0.64, blue: 0.22, alpha: 1.0).cgColor
        collapsedRightDot.layer?.shadowColor = NSColor.systemOrange.cgColor
        collapsedRightDot.layer?.shadowRadius = 4
        collapsedRightDot.layer?.shadowOpacity = 0.85
        collapsedRightDot.layer?.shadowOffset = .zero
        collapsedRightDot.translatesAutoresizingMaskIntoConstraints = false
        collapsedRightDot.isHidden = true
        NSLayoutConstraint.activate([
            collapsedRightDot.widthAnchor.constraint(equalToConstant: 7),
            collapsedRightDot.heightAnchor.constraint(equalToConstant: 7)
        ])

        collapsedMetricLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        collapsedMetricLabel.textColor = NSColor(srgbRed: 0.78, green: 0.84, blue: 0.94, alpha: 0.95)
        collapsedMetricLabel.alignment = .right
        collapsedMetricLabel.lineBreakMode = .byTruncatingTail
        collapsedMetricLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        rightWingContainer.orientation = .horizontal
        rightWingContainer.alignment = .centerY
        rightWingContainer.spacing = 6
        rightWingContainer.translatesAutoresizingMaskIntoConstraints = false
        rightWingContainer.addArrangedSubview(collapsedRightSpacer)
        rightWingContainer.addArrangedSubview(collapsedRightDot)
        rightWingContainer.addArrangedSubview(collapsedMetricLabel)

        collapsedBar.addArrangedSubview(leftWingContainer)
        collapsedBar.addArrangedSubview(collapsedNotchGapView)
        collapsedBar.addArrangedSubview(rightWingContainer)

        let equalWings = leftWingContainer.widthAnchor.constraint(equalTo: rightWingContainer.widthAnchor)
        equalWings.priority = .required
        equalWings.isActive = false
        collapsedEqualWingsConstraint = equalWings
    }

    public func preferredCollapsedPillWidth(notchReservedWidth: CGFloat = 0) -> CGFloat {
        guard let manager else { return 196 }
        let leftText = manager.collapsedStatusText
        let metrics = manager.orderedEnabledCollapsedMetrics
        let now = Date()
        let leftFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        let rightFont = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)

        let leftTextWidth: CGFloat = leftText.map {
            ceil(NSAttributedString(string: $0, attributes: [.font: leftFont]).size().width)
        } ?? 0
        // Reserve room for the widest selected metric so the panel does not resize as it rotates.
        let rightTextWidth = metrics.map { metric in
            let text = manager.latestSnapshot.formatCollapsedMetric(metric, now: now)
            return ceil(NSAttributedString(string: text, attributes: [.font: rightFont]).size().width)
        }.max() ?? 0

        if notchReservedWidth > 0 {
            let leftWingNeeded = 6 + (leftTextWidth > 0 ? (6 + leftTextWidth) : 0)
            let rightWingNeeded = rightTextWidth
            let wingWidth = max(leftWingNeeded, rightWingNeeded, 36)
            return ceil(notchReservedWidth + wingWidth * 2 + 26 + 12)
        }

        var width: CGFloat = 26 + 6 + 6 // edgeInsets (13*2) + dot (6) + dot spacing (6)
        width += leftTextWidth + rightTextWidth
        if leftText != nil && !metrics.isEmpty {
            width += 16
        } else if leftText != nil || !metrics.isEmpty {
            width += 4
        }
        return max(136, ceil(width))
    }

    public static func preloadShelfPreviewsSynchronouslyForTesting(_ urls: [URL]) {
        for url in urls {
            ShelfPreviewProvider.shared.preloadSynchronously(for: url)
        }
    }

    func setupHUDBar() {
        hudContainer.translatesAutoresizingMaskIntoConstraints = false
        hudContainer.wantsLayer = true
        hudContainer.layer?.masksToBounds = true

        hudBar.orientation = .horizontal
        hudBar.alignment = .centerY
        hudBar.spacing = 12
        hudBar.edgeInsets = NSEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        hudBar.translatesAutoresizingMaskIntoConstraints = false
        hudContainer.addSubview(hudBar)

        // Keep the row below the notch and clip it while the panel grows into place.
        let top = hudBar.topAnchor.constraint(equalTo: hudContainer.topAnchor)
        hudTopConstraint = top
        NSLayoutConstraint.activate([
            top,
            hudBar.leadingAnchor.constraint(equalTo: hudContainer.leadingAnchor),
            hudBar.trailingAnchor.constraint(equalTo: hudContainer.trailingAnchor),
            hudBar.heightAnchor.constraint(equalToConstant: IslandGeometry.hudRowHeight)
        ])

        hudIconBadge.wantsLayer = true
        hudIconBadge.layer?.cornerRadius = 12
        hudIconBadge.layer?.backgroundColor = NSColor.clear.cgColor
        hudIconBadge.translatesAutoresizingMaskIntoConstraints = false

        hudIconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        hudIconView.contentTintColor = NSColor(white: 0.86, alpha: 1.0)
        hudIconView.translatesAutoresizingMaskIntoConstraints = false
        hudIconBadge.addSubview(hudIconView)

        NSLayoutConstraint.activate([
            hudIconBadge.widthAnchor.constraint(equalToConstant: 26),
            hudIconBadge.heightAnchor.constraint(equalToConstant: 26),
            hudIconView.centerXAnchor.constraint(equalTo: hudIconBadge.centerXAnchor),
            hudIconView.centerYAnchor.constraint(equalTo: hudIconBadge.centerYAnchor)
        ])

        hudTitleLabel.font = .monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        hudTitleLabel.textColor = .white
        hudTitleLabel.lineBreakMode = .byTruncatingTail
        hudTitleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        hudDetailLabel.font = .systemFont(ofSize: 11)
        hudDetailLabel.textColor = IslandColors.mutedText
        hudDetailLabel.lineBreakMode = .byTruncatingTail
        hudDetailLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        hudProgressBar.gradientColors = [
            NSColor(srgbRed: 0.88, green: 0.96, blue: 1.0, alpha: 1.0),
            NSColor(srgbRed: 0.65, green: 0.88, blue: 1.0, alpha: 1.0)
        ]
        hudProgressBar.isHidden = true

        let hudTextStack = NSStackView(views: [hudTitleLabel, hudDetailLabel, hudProgressBar])
        hudTextStack.orientation = .vertical
        hudTextStack.alignment = .leading
        hudTextStack.spacing = 4
        hudTextStack.translatesAutoresizingMaskIntoConstraints = false
        hudProgressBar.widthAnchor.constraint(equalTo: hudTextStack.widthAnchor).isActive = true

        hudBar.addArrangedSubview(hudIconBadge)
        hudBar.addArrangedSubview(hudTextStack)
    }

    func setupExpandedContainer() {
        expandedContainer.orientation = .vertical
        expandedContainer.alignment = .leading
        expandedContainer.spacing = 10
        expandedContainer.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        expandedContainer.translatesAutoresizingMaskIntoConstraints = false

        // Header row — Brand left, frosted utility pills center, circular controls right
        let headerRow = NSStackView()
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.spacing = 8
        headerRow.translatesAutoresizingMaskIntoConstraints = false

        let brandBadge = NSView()
        brandBadge.wantsLayer = true
        brandBadge.layer?.cornerCurve = .continuous
        brandBadge.layer?.cornerRadius = 7
        brandBadge.layer?.backgroundColor = IslandColors.accent.withAlphaComponent(0.20).cgColor
        brandBadge.layer?.borderWidth = 0.8
        brandBadge.layer?.borderColor = IslandColors.accent.withAlphaComponent(0.48).cgColor
        brandBadge.translatesAutoresizingMaskIntoConstraints = false
        let brandSymbol = NSImageView()
        brandSymbol.image = NSImage(systemSymbolName: "gearshape.2.fill", accessibilityDescription: nil)
        brandSymbol.symbolConfiguration = .init(pointSize: 11.5, weight: .semibold)
        brandSymbol.contentTintColor = IslandColors.accent
        brandSymbol.translatesAutoresizingMaskIntoConstraints = false
        brandBadge.addSubview(brandSymbol)
        NSLayoutConstraint.activate([
            brandBadge.widthAnchor.constraint(equalToConstant: 24),
            brandBadge.heightAnchor.constraint(equalToConstant: 24),
            brandSymbol.centerXAnchor.constraint(equalTo: brandBadge.centerXAnchor),
            brandSymbol.centerYAnchor.constraint(equalTo: brandBadge.centerYAnchor)
        ])

        let brandName = NSTextField(labelWithString: "MakeTools")
        brandName.font = .systemFont(ofSize: 14, weight: .bold)
        brandName.textColor = .white
        brandName.setContentHuggingPriority(.required, for: .horizontal)

        expandedClockLabel.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .medium)
        expandedClockLabel.textColor = IslandColors.accent
        expandedClockLabel.lineBreakMode = .byTruncatingTail
        expandedClockLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        expandedClockLabel.isHidden = true

        expandedBatteryIcon.isHidden = true
        expandedBatteryLabel.isHidden = true

        let leftSpacer = NSView()
        leftSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let clipboardPill = IslandChipButton(
            title: L10n.text("island.clipboard", "剪贴板 ▾"),
            symbolName: "doc.on.clipboard",
            fontSize: 11,
            horizontalPadding: 14,
            height: 25,
            target: self,
            action: #selector(handleShowClipboardHistory(_:))
        )
        clipboardPill.toolTip = L10n.text("island.showClipboardHistory", "显示剪贴板历史")
        clipboardPill.setAccessibilityLabel(L10n.text("island.showClipboardHistory", "显示剪贴板历史"))
        topClipboardPill = clipboardPill

        let passwordPill = IslandChipButton(
            title: L10n.text("island.passwordBook", "密码本"),
            symbolName: "key.fill",
            fontSize: 11,
            horizontalPadding: 14,
            height: 25,
            target: self,
            action: #selector(handleOpenPasswordBook(_:))
        )
        passwordPill.toolTip = L10n.text("island.passwordBook", "密码本")
        passwordPill.setAccessibilityLabel(L10n.text("island.passwordBook", "密码本"))

        let rightSpacer = NSView()
        rightSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        pinButton.target = self
        pinButton.action = #selector(handlePinTapped(_:))

        let openAppBtn = IslandIconButton(
            symbolName: "arrow.up.right.square",
            accessibilityLabel: L10n.text("menu.openMaketools", "打开 MakeTools 主窗口"),
            diameter: 25,
            pointSize: 10.5,
            target: self,
            action: #selector(handleOpenMainWindow(_:))
        )
        let collapseBtn = IslandIconButton(
            symbolName: "chevron.up",
            accessibilityLabel: L10n.text("island.collapseDynamicIsland", "收起灵动岛"),
            diameter: 25,
            pointSize: 10.5,
            target: self,
            action: #selector(handleCollapseTapped(_:))
        )

        headerRow.addArrangedSubview(brandBadge)
        headerRow.addArrangedSubview(brandName)
        headerRow.addArrangedSubview(expandedClockLabel)
        headerRow.addArrangedSubview(leftSpacer)
        headerRow.addArrangedSubview(clipboardPill)
        headerRow.addArrangedSubview(passwordPill)
        headerRow.addArrangedSubview(rightSpacer)
        toolNavigator.target = self
        toolNavigator.action = #selector(showToolNavigator(_:))
        toolNavigator.setAccessibilityLabel(L10n.text("island.openToolsMenu", "跳转到工具卡片"))
        headerRow.addArrangedSubview(toolNavigator)
        editLayoutButton.target = self
        editLayoutButton.action = #selector(openLayoutEditor(_:))
        headerRow.addArrangedSubview(editLayoutButton)
        headerRow.addArrangedSubview(pinButton)
        headerRow.addArrangedSubview(openAppBtn)
        headerRow.addArrangedSubview(collapseBtn)

        expandedBody.orientation = .horizontal
        expandedBody.alignment = .top
        expandedBody.spacing = IslandExpandedLayout.spacing
        expandedBody.distribution = .fillEqually
        expandedBody.translatesAutoresizingMaskIntoConstraints = false
        expandedScroll.drawsBackground = false
        expandedScroll.hasVerticalScroller = true
        expandedScroll.autohidesScrollers = true
        expandedScroll.scrollerStyle = .overlay
        expandedScroll.scrollerKnobStyle = .light
        expandedScroll.verticalScrollElasticity = .none
        expandedScroll.setAccessibilityLabel(L10n.text("island.toolsArea", "工具卡片"))
        expandedScroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        expandedScroll.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        expandedScroll.translatesAutoresizingMaskIntoConstraints = false
        expandedDocument.translatesAutoresizingMaskIntoConstraints = false
        expandedScroll.documentView = expandedDocument
        bentoHost.orientation = .vertical
        bentoHost.alignment = .leading
        bentoHost.translatesAutoresizingMaskIntoConstraints = false
        expandedDocument.addSubview(bentoHost)

        NSLayoutConstraint.activate([
            expandedDocument.topAnchor.constraint(equalTo: expandedScroll.contentView.topAnchor),
            expandedDocument.leadingAnchor.constraint(equalTo: expandedScroll.contentView.leadingAnchor),
            expandedDocument.widthAnchor.constraint(equalTo: expandedScroll.contentView.widthAnchor),
            bentoHost.topAnchor.constraint(equalTo: expandedDocument.topAnchor),
            bentoHost.leadingAnchor.constraint(equalTo: expandedDocument.leadingAnchor),
            bentoHost.trailingAnchor.constraint(equalTo: expandedDocument.trailingAnchor),
            bentoHost.bottomAnchor.constraint(equalTo: expandedDocument.bottomAnchor)
        ])

        systemCard = buildSystemCard()
        audioCard = buildAudioAndKeepAwakeCard()
        timerCard = buildTimerCard()
        calendarCard = buildCalendarCard()
        lanTransferCard = buildLANTransferCard()
        shortcutCard = buildShortcutCommandsCard()
        serverConnectionsCard = buildServerConnectionsCard()
        bookmarkCard = buildBookmarkCard()
        quickToolsCard = buildQuickToolsCard()
        webBookmarks = (try? webBookmarkStore.load()) ?? []
        refreshBookmarkCard()
        shelfCard = buildShelfCard()
        // Footer row (22pt): Clipboard history
        footerRow.orientation = .horizontal
        footerRow.alignment = .centerY
        footerRow.spacing = 5
        footerRow.translatesAutoresizingMaskIntoConstraints = false

        let historyButton = IslandChipButton(
            title: L10n.text("island.clipboard", "剪贴板 ▾"), horizontalPadding: 12, height: 20,
            target: self, action: #selector(handleShowClipboardHistory(_:))
        )
        historyButton.toolTip = L10n.text("island.showClipboardHistory", "显示剪贴板历史")
        historyButton.setAccessibilityLabel(L10n.text("island.showClipboardHistory", "显示剪贴板历史"))
        historyButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        clipboardIndexLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
        clipboardIndexLabel.textColor = NSColor(white: 0.56, alpha: 1.0)
        clipboardIndexLabel.setContentHuggingPriority(.required, for: .horizontal)

        clipboardLabel.font = .systemFont(ofSize: 11)
        clipboardLabel.textColor = NSColor(white: 0.78, alpha: 1.0)
        clipboardLabel.lineBreakMode = .byTruncatingTail
        clipboardLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let footerSpacer = NSView()
        footerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let prevClipBtn = IslandChipButton(title: "‹", fontSize: 11, horizontalPadding: 8, height: 19, target: self, action: #selector(handlePrevClipboard(_:)))
        let nextClipBtn = IslandChipButton(title: "›", fontSize: 11, horizontalPadding: 8, height: 19, target: self, action: #selector(handleNextClipboard(_:)))
        let copyClipBtn = IslandChipButton(title: L10n.text("island.copy", "复制"), fontSize: 10, horizontalPadding: 9, height: 19, target: self, action: #selector(handleCopyClipboard(_:)))

        footerRow.addArrangedSubview(historyButton)
        footerRow.addArrangedSubview(clipboardIndexLabel)
        footerRow.addArrangedSubview(clipboardLabel)
        footerRow.addArrangedSubview(footerSpacer)
        footerRow.addArrangedSubview(prevClipBtn)
        footerRow.addArrangedSubview(nextClipBtn)
        footerRow.addArrangedSubview(copyClipBtn)

        expandedContainer.addArrangedSubview(headerRow)
        expandedContainer.addArrangedSubview(expandedBody)
        expandedContainer.addArrangedSubview(footerRow)

        footerDivider.wantsLayer = true
        footerDivider.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        footerDivider.translatesAutoresizingMaskIntoConstraints = false
        expandedContainer.addSubview(footerDivider)
        NSLayoutConstraint.activate([
            headerRow.widthAnchor.constraint(equalTo: expandedContainer.widthAnchor, constant: -32),
            headerRow.heightAnchor.constraint(equalToConstant: 26),
            expandedBody.widthAnchor.constraint(equalTo: expandedContainer.widthAnchor, constant: -32),
            footerRow.widthAnchor.constraint(equalTo: expandedContainer.widthAnchor, constant: -32),
            footerRow.heightAnchor.constraint(equalToConstant: 22),
            footerDivider.bottomAnchor.constraint(equalTo: footerRow.topAnchor, constant: -3),
            footerDivider.leadingAnchor.constraint(equalTo: footerRow.leadingAnchor),
            footerDivider.trailingAnchor.constraint(equalTo: footerRow.trailingAnchor),
            footerDivider.heightAnchor.constraint(equalToConstant: 0.5)
        ])

        rebuildExpandedLayoutIfNeeded()
    }

}
