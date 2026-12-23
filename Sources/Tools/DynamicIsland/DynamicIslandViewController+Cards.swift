import AppKit

extension DynamicIslandViewController {
    // MARK: - Card Builders

    func makeSettingsCard(title: String, symbol: String, views: [NSView]) -> NSView {
        let card = ToolSurfaceView(elevated: true)
        card.translatesAutoresizingMaskIntoConstraints = false

        let inner = NSStackView()
        inner.orientation = .vertical
        inner.alignment = .leading
        inner.spacing = 12
        inner.translatesAutoresizingMaskIntoConstraints = false

        let header = ToolAppearance.sectionTitle(title, symbol: symbol)
        inner.addArrangedSubview(header)
        header.widthAnchor.constraint(equalTo: inner.widthAnchor).isActive = true

        for view in views {
            inner.addArrangedSubview(view)
            view.widthAnchor.constraint(equalTo: inner.widthAnchor).isActive = true
        }

        card.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            inner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            inner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            inner.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18)
        ])
        return card
    }

    func makeSwitchRow(title: String, toggle: NSSwitch, action: Selector) -> NSView {
        toggle.target = self
        toggle.action = action
        toggle.controlSize = .small
        toggle.setAccessibilityLabel(title)

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13)
        label.isSelectable = true

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [label, spacer, toggle])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    func buildHeroControlCard() -> NSView {
        enabledSwitch.target = self
        enabledSwitch.action = #selector(handleEnabledChanged(_:))
        enabledSwitch.controlSize = .small
        enabledSwitch.setAccessibilityLabel(L10n.text("island.enableDynamicIsland", "启用系统灵动岛"))

        let enableLabel = NSTextField(labelWithString: L10n.text("island.enableDynamicIsland", "启用系统灵动岛"))
        enableLabel.font = .systemFont(ofSize: 13, weight: .medium)

        let toggleExpandBtn = NSButton(title: L10n.text("menu.expandOrCollapseDynamicIsland", "展开 / 收起灵动岛"), target: self, action: #selector(handleToggleExpand(_:)))
        ToolAppearance.configure(toggleExpandBtn, symbol: "arrow.up.and.down")

        let hudDemoBtn = NSButton(title: L10n.text("island.showDemoAlert", "发送灵动提示演示"), target: self, action: #selector(handleDemoHUD(_:)))
        ToolAppearance.configure(hudDemoBtn, symbol: "bell")

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let actionRow = NSStackView(views: [enableLabel, enabledSwitch, spacer, toggleExpandBtn, hudDemoBtn])
        actionRow.orientation = .horizontal
        actionRow.alignment = .centerY
        actionRow.spacing = 10

        return makeSettingsCard(
            title: L10n.text("island.shortcuts", "快捷操作"),
            symbol: "sparkles",
            views: [previewStage, actionRow]
        )
    }

    func buildTelemetryAndFocusBentoRow() -> NSView {
        let telemetryCard = buildTelemetryCard()
        let focusCard = buildFocusCard()

        let row = NSStackView(views: [telemetryCard, focusCard])
        row.orientation = .horizontal
        row.alignment = .top
        row.distribution = .fillEqually
        row.spacing = 14
        row.translatesAutoresizingMaskIntoConstraints = false
        telemetryCard.heightAnchor.constraint(equalTo: focusCard.heightAnchor).isActive = true
        return row
    }

    func makeTelemetryRow(label: String, bar: ToolProgressBar, valueLabel: NSTextField, color: NSColor) -> NSView {
        let titleField = NSTextField(labelWithString: label)
        titleField.font = .systemFont(ofSize: 12, weight: .medium)
        titleField.textColor = .secondaryLabelColor
        titleField.widthAnchor.constraint(equalToConstant: 42).isActive = true

        bar.fillColor = color
        bar.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)

        valueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        valueLabel.alignment = .right
        valueLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 56).isActive = true

        let row = NSStackView(views: [titleField, bar, valueLabel])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        return row
    }

    func buildTelemetryCard() -> NSView {
        let cpuRow = makeTelemetryRow(label: "CPU", bar: cpuBar, valueLabel: cpuValueLabel, color: .systemTeal)
        let memRow = makeTelemetryRow(label: L10n.text("island.memory", "内存"), bar: memBar, valueLabel: memValueLabel, color: ToolAppearance.accent)
        let batRow = makeTelemetryRow(label: L10n.text("island.battery", "电池"), bar: batteryBar, valueLabel: batteryValueLabel, color: ToolAppearance.emerald)

        let netTitle = NSTextField(labelWithString: L10n.text("island.networkSpeed", "网速"))
        netTitle.font = .systemFont(ofSize: 12, weight: .medium)
        netTitle.textColor = .secondaryLabelColor

        let netSpacer = NSView()
        netSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        networkValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        networkValueLabel.textColor = .labelColor
        networkValueLabel.alignment = .right

        let netRow = NSStackView(views: [netTitle, netSpacer, networkValueLabel])
        netRow.orientation = .horizontal
        netRow.alignment = .centerY
        netRow.spacing = 8

        return makeSettingsCard(
            title: L10n.text("island.performance", "实时状态"),
            symbol: "chart.bar.fill",
            views: [cpuRow, memRow, batRow, netRow]
        )
    }

    func buildFocusCard() -> NSView {
        timerDisplayLabel.font = .monospacedDigitSystemFont(ofSize: 32, weight: .bold)
        timerDisplayLabel.alignment = .center
        timerDisplayLabel.isSelectable = true

        ToolAppearance.configurePrimary(timerToggleButton, symbol: "play.fill")
        timerToggleButton.target = self
        timerToggleButton.action = #selector(handleTimerToggle(_:))

        let resetBtn = NSButton(title: L10n.text("island.reset", "重置"), target: self, action: #selector(handleTimerReset(_:)))
        ToolAppearance.configure(resetBtn, symbol: "arrow.counterclockwise")

        let p5 = NSButton(title: "5m", target: self, action: #selector(handlePreset5(_:)))
        p5.bezelStyle = .rounded
        p5.controlSize = .small
        let p15 = NSButton(title: "15m", target: self, action: #selector(handlePreset15(_:)))
        p15.bezelStyle = .rounded
        p15.controlSize = .small
        let p25 = NSButton(title: "25m", target: self, action: #selector(handlePreset25(_:)))
        p25.bezelStyle = .rounded
        p25.controlSize = .small

        ToolAppearance.configure(keepAwakeQuickButton, symbol: "cup.and.saucer.fill")
        keepAwakeQuickButton.target = self
        keepAwakeQuickButton.action = #selector(handleKeepAwakeQuick(_:))

        focusControls = [timerToggleButton, resetBtn, p5, p15, p25]

        let presetsRow = NSStackView(views: [p5, p15, p25])
        presetsRow.orientation = .horizontal
        presetsRow.alignment = .centerY
        presetsRow.spacing = 6

        let actionRow = NSStackView(views: [timerToggleButton, resetBtn, keepAwakeQuickButton])
        actionRow.orientation = .horizontal
        actionRow.alignment = .centerY
        actionRow.spacing = 8

        let centerStack = NSStackView(views: [timerDisplayLabel, presetsRow, actionRow])
        centerStack.orientation = .vertical
        centerStack.alignment = .centerX
        centerStack.spacing = 10

        return makeSettingsCard(
            title: L10n.text("island.focusAndKeepAwake", "专注与防休眠"),
            symbol: "timer",
            views: [centerStack]
        )
    }

    func buildGuideCard() -> NSView {
        let guideLabel = NSTextField(wrappingLabelWithString: L10n.text("island.shortcutPressCmdShiftDToExpand", "• 快捷键：按下 Cmd + Shift + D 可随时展开或收起灵动岛\n• 后台常驻：点击主窗口左上角红色关闭按钮后，应用会从程序坞（Dock）隐藏并保持灵动岛运行，可在灵动岛或顶部菜单栏图标重新打开主窗口\n• 拖放与预览：拖动文件时灵动岛会自动弹出，九宫格支持图片缩略图、文本内容预览、点选切换、拖出及系统分享 / 隔空投送"))
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        guideLabel.attributedStringValue = NSAttributedString(
            string: guideLabel.stringValue,
            attributes: [
                .font: NSFont.systemFont(ofSize: 12),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: paragraph
            ]
        )
        guideLabel.isSelectable = true
        guideLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return ToolAppearance.section(guideLabel, fill: ToolAppearance.elevatedSurface, inset: 14)
    }

    func buildExpandedLayoutCard() -> NSView {
        expandedOrderLabel.font = .systemFont(ofSize: 12)
        expandedOrderLabel.textColor = .secondaryLabelColor
        let edit = NSButton(title: L10n.text("island.layout.edit", "编辑布局…"), target: self, action: #selector(openLayoutEditor(_:)))
        ToolAppearance.configure(edit, symbol: "square.grid.2x2")
        let row = NSStackView(views: [edit, expandedOrderLabel])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        return makeSettingsCard(title: L10n.text("island.expandedPanelLayout.220", "展开面板布局"),
                                symbol: "rectangle.split.2x2", views: [row])
    }

    func buildCollapsedDisplayCard() -> NSView {
        customTitleSwitch.target = self
        customTitleSwitch.action = #selector(handleCustomTitleSwitchChanged(_:))
        customTitleSwitch.controlSize = .small
        customTitleSwitch.setAccessibilityLabel(L10n.text("island.showCustomTextOnTheLeft", "显示左侧自定义文字"))

        let customLabel = NSTextField(labelWithString: L10n.text("island.showCustomTextOnTheLeft", "显示左侧自定义文字"))
        customLabel.font = .systemFont(ofSize: 13)
        customLabel.isSelectable = true

        customTitleField.placeholderString = L10n.text("island.enterCustomTextSuchAsMaketoolsOr", "输入自定义文案，如 MakeTools / 工作模式")
        customTitleField.font = .systemFont(ofSize: 12.5)
        customTitleField.delegate = self
        customTitleField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let customRow = NSStackView(views: [customLabel, customTitleField, spacer, customTitleSwitch])
        customRow.orientation = .horizontal
        customRow.alignment = .centerY
        customRow.spacing = 10
        customRow.translatesAutoresizingMaskIntoConstraints = false
        customTitleField.widthAnchor.constraint(greaterThanOrEqualToConstant: 144).isActive = true

        let metricsCaption = NSTextField(wrappingLabelWithString: L10n.text("island.chooseWhichLiveMetricsToShowMultiple", "选择要显示的实时指标。勾选多项时，每 3 秒轮播一项。"))
        metricsCaption.font = .systemFont(ofSize: 12)
        metricsCaption.textColor = .secondaryLabelColor
        metricsCaption.isSelectable = true
        metricsCaption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        collapsedMetricCheckboxes.removeAll()
        let items = CollapsedMetricItem.allCases
        var gridRows: [[NSView]] = []
        for rowStart in stride(from: 0, to: items.count, by: 3) {
            var rowCells: [NSView] = []
            for offset in 0..<3 {
                let idx = rowStart + offset
                if idx < items.count {
                    let item = items[idx]
                    let checkbox = NSButton(
                        checkboxWithTitle: item.displayTitle,
                        target: self,
                        action: #selector(handleCollapsedMetricToggled(_:))
                    )
                    checkbox.tag = idx
                    checkbox.font = .systemFont(ofSize: 12.5)
                    collapsedMetricCheckboxes[item] = checkbox
                    rowCells.append(checkbox)
                } else {
                    rowCells.append(NSView())
                }
            }
            gridRows.append(rowCells)
        }

        let metricsGrid = NSGridView(views: gridRows)
        metricsGrid.rowSpacing = 8
        metricsGrid.columnSpacing = 24
        metricsGrid.xPlacement = .leading
        metricsGrid.yPlacement = .center
        metricsGrid.translatesAutoresizingMaskIntoConstraints = false

        let metricsRow = NSView()
        metricsRow.addSubview(metricsGrid)
        NSLayoutConstraint.activate([
            metricsGrid.leadingAnchor.constraint(equalTo: metricsRow.leadingAnchor),
            metricsGrid.trailingAnchor.constraint(lessThanOrEqualTo: metricsRow.trailingAnchor),
            metricsGrid.topAnchor.constraint(equalTo: metricsRow.topAnchor),
            metricsGrid.bottomAnchor.constraint(equalTo: metricsRow.bottomAnchor)
        ])

        collapsedWidthSlider.isContinuous = true
        collapsedWidthSlider.target = self
        collapsedWidthSlider.action = #selector(handleCollapsedWidthSliderChanged(_:))
        collapsedWidthSlider.controlSize = .small
        collapsedWidthSlider.setAccessibilityLabel(L10n.text("island.collapsedIslandWidth", "灵动岛收起长度"))
        collapsedWidthSlider.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let widthTitleLabel = NSTextField(labelWithString: L10n.text("island.collapsedIslandWidth", "灵动岛收起长度"))
        widthTitleLabel.font = .systemFont(ofSize: 13)
        widthTitleLabel.isSelectable = true

        collapsedWidthValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        collapsedWidthValueLabel.textColor = .secondaryLabelColor
        collapsedWidthValueLabel.alignment = .right
        collapsedWidthValueLabel.translatesAutoresizingMaskIntoConstraints = false
        collapsedWidthValueLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 82).isActive = true

        collapsedWidthAutoButton.bezelStyle = .rounded
        collapsedWidthAutoButton.controlSize = .small
        collapsedWidthAutoButton.target = self
        collapsedWidthAutoButton.action = #selector(handleCollapsedWidthAutoReset(_:))

        let widthRow = NSStackView(views: [widthTitleLabel, collapsedWidthSlider, collapsedWidthValueLabel, collapsedWidthAutoButton])
        widthRow.orientation = .horizontal
        widthRow.alignment = .centerY
        widthRow.spacing = 10
        widthRow.translatesAutoresizingMaskIntoConstraints = false
        collapsedWidthSlider.widthAnchor.constraint(greaterThanOrEqualToConstant: 180).isActive = true

        collapsedPreviewLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        collapsedPreviewLabel.textColor = .secondaryLabelColor
        collapsedPreviewLabel.isSelectable = true
        collapsedPreviewLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        return makeSettingsCard(
            title: L10n.text("island.collapsedDisplay", "收起时显示"),
            symbol: "rectangle.compress.vertical",
            views: [customRow, metricsCaption, metricsRow, widthRow, collapsedPreviewLabel]
        )
    }

    func buildFeaturesCard() -> NSView {
        featureSwitches.removeAll()
        var rows: [NSView] = []

        for (index, feature) in DynamicIslandFeature.allCases.enumerated() {
            let icon = ToolAppearance.tile(feature.symbolName, side: 32, size: 14)

            let nameLabel = NSTextField(labelWithString: feature.title)
            nameLabel.font = .systemFont(ofSize: 13, weight: .medium)
            nameLabel.isSelectable = true

            let descLabel = NSTextField(wrappingLabelWithString: feature.subtitle)
            descLabel.font = .systemFont(ofSize: 11.5)
            descLabel.textColor = .secondaryLabelColor
            descLabel.isSelectable = true
            descLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            let textStack = NSStackView(views: [nameLabel, descLabel])
            textStack.orientation = .vertical
            textStack.alignment = .leading
            textStack.spacing = 2
            textStack.translatesAutoresizingMaskIntoConstraints = false
            descLabel.widthAnchor.constraint(equalTo: textStack.widthAnchor).isActive = true

            let toggle = NSSwitch()
            toggle.controlSize = .small
            toggle.setAccessibilityLabel(feature.title)
            toggle.tag = index
            toggle.target = self
            toggle.action = #selector(handleFeatureSwitchChanged(_:))
            toggle.setContentHuggingPriority(.required, for: .horizontal)
            featureSwitches[feature] = toggle

            let spacer = NSView()
            spacer.setContentHuggingPriority(.fittingSizeCompression, for: .horizontal)
            let row = NSStackView(views: [icon, textStack, spacer, toggle])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 12
            row.translatesAutoresizingMaskIntoConstraints = false
            rows.append(row)

            if index < DynamicIslandFeature.allCases.count - 1 {
                let divider = ToolSurfaceView(fill: ToolAppearance.line, radius: 0, border: nil)
                divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
                divider.translatesAutoresizingMaskIntoConstraints = false
                rows.append(divider)
            }
        }

        return makeSettingsCard(title: L10n.text("island.features", "功能模块"), symbol: "square.grid.2x2", views: rows)
    }

    func buildAppearanceCard() -> NSView {
        let styleLabel = NSTextField(labelWithString: L10n.text("island.displayStyle", "显示样式"))
        styleLabel.font = .systemFont(ofSize: 13)
        styleLabel.isSelectable = true

        styleSegmented.target = self
        styleSegmented.action = #selector(handleStyleChanged(_:))

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let styleRow = NSStackView(views: [styleLabel, spacer, styleSegmented])
        styleRow.orientation = .horizontal
        styleRow.alignment = .centerY
        styleRow.translatesAutoresizingMaskIntoConstraints = false

        let materialTitle = L10n.text("island.material.title", "外观材质")
        let materialLabel = NSTextField(labelWithString: materialTitle)
        materialLabel.font = .systemFont(ofSize: 13)
        materialPicker.addItems(withTitles: DynamicIslandMaterial.allCases.map(\.title))
        (materialPicker.cell as? NSPopUpButtonCell)?.altersStateOfSelectedItem = false
        materialPicker.menu?.delegate = self
        materialPicker.setAccessibilityLabel(materialTitle)
        materialPicker.target = self
        materialPicker.action = #selector(handleMaterialChanged(_:))
        let materialSpacer = NSView()
        materialSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let materialRow = NSStackView(views: [materialLabel, materialSpacer, materialPicker])
        materialRow.orientation = .horizontal
        materialRow.alignment = .centerY

        materialSwatchButtons.removeAll()
        let swatchButtons: [NSView] = DynamicIslandMaterial.allCases.map { material in
            let swatch = IslandMaterialSwatchButton(
                material: material,
                target: self,
                action: #selector(handleMaterialSwatchClicked(_:))
            )
            materialSwatchButtons[material] = swatch
            return swatch
        }
        let swatchesRow = NSStackView(views: swatchButtons)
        swatchesRow.orientation = .horizontal
        swatchesRow.alignment = .centerY
        swatchesRow.distribution = .fillEqually
        swatchesRow.spacing = 8
        swatchesRow.translatesAutoresizingMaskIntoConstraints = false

        let hoverRow = makeSwitchRow(title: L10n.text("island.expandOnHoverAndCollapseWhenThe", "指针悬停时展开，移出时收起"), toggle: hoverSwitch, action: #selector(handleHoverChanged(_:)))
        let dragRow = makeSwitchRow(title: L10n.text("island.expandDynamicIslandWhenDraggingFiles", "拖动文件时展开灵动岛"), toggle: dragExpandSwitch, action: #selector(handleDragExpandChanged(_:)))

        return makeSettingsCard(title: L10n.text("island.appearanceAndInteraction", "外观与交互"), symbol: "slider.horizontal.3", views: [styleRow, materialRow, swatchesRow, hoverRow, dragRow])
    }

}
