import AppKit

extension DynamicIslandContentView {
    func makeCardHeader(symbolName: String, title: String) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 11.5, weight: .medium)
        label.textColor = IslandColors.mutedText
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    func buildSystemCard() -> IslandCardView {
        let card = IslandCardView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6.5
        stack.translatesAutoresizingMaskIntoConstraints = false

        let headerTitle = makeCardHeader(symbolName: "cpu", title: L10n.text("island.performance", "系统状态"))

        func configureMetricRow(_ group: NSStackView, name: String, bar: IslandProgressBar, value: NSTextField, gradient: [NSColor]) {
            let nameLabel = NSTextField(labelWithString: name)
            nameLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
            nameLabel.textColor = IslandColors.mutedText
            nameLabel.widthAnchor.constraint(equalToConstant: 26).isActive = true

            bar.gradientColors = gradient
            bar.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)

            value.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
            value.textColor = IslandColors.text
            value.alignment = .right
            value.widthAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true

            group.orientation = .horizontal
            group.alignment = .centerY
            group.spacing = 7
            group.addArrangedSubview(nameLabel)
            group.addArrangedSubview(bar)
            group.addArrangedSubview(value)
        }

        configureMetricRow(
            cpuGroup, name: "CPU", bar: cpuBar, value: cpuValueLabel,
            gradient: [NSColor(srgbRed: 0.22, green: 0.74, blue: 0.97, alpha: 1), NSColor(srgbRed: 0.23, green: 0.51, blue: 0.96, alpha: 1)]
        )
        configureMetricRow(
            memGroup, name: L10n.text("island.memory", "内存"), bar: memBar, value: memValueLabel,
            gradient: [NSColor(srgbRed: 0.38, green: 0.65, blue: 0.98, alpha: 1), NSColor(srgbRed: 0.51, green: 0.55, blue: 0.97, alpha: 1)]
        )
        configureMetricRow(
            batteryGroup, name: L10n.text("island.battery", "电池"), bar: batteryBar, value: batteryValueLabel,
            gradient: [NSColor(srgbRed: 0.20, green: 0.83, blue: 0.60, alpha: 1), NSColor(srgbRed: 0.13, green: 0.77, blue: 0.37, alpha: 1)]
        )

        for (label, title) in [
            (uploadSpeedLabel, L10n.text("island.uploadSpeed", "上行网速")),
            (downloadSpeedLabel, L10n.text("island.downloadSpeed", "下行网速"))
        ] {
            label.font = .monospacedDigitSystemFont(ofSize: 10, weight: .medium)
            label.textColor = IslandColors.mutedText
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            label.toolTip = title
            label.setAccessibilityLabel(title)
        }

        let netRow = NSStackView(views: [uploadSpeedLabel, downloadSpeedLabel])
        netRow.orientation = .horizontal
        netRow.alignment = .centerY
        netRow.spacing = 8

        stack.addArrangedSubview(headerTitle)
        stack.addArrangedSubview(cpuGroup)
        stack.addArrangedSubview(memGroup)
        stack.addArrangedSubview(batteryGroup)
        stack.addArrangedSubview(netRow)

        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -9),
            headerTitle.widthAnchor.constraint(equalTo: stack.widthAnchor),
            cpuGroup.widthAnchor.constraint(equalTo: stack.widthAnchor),
            memGroup.widthAnchor.constraint(equalTo: stack.widthAnchor),
            batteryGroup.widthAnchor.constraint(equalTo: stack.widthAnchor),
            netRow.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor)
        ])
        return card
    }

    func buildAudioAndKeepAwakeCard() -> IslandCardView {
        let card = IslandCardView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false

        let header = makeCardHeader(symbolName: "speaker.wave.2", title: L10n.text("island.audioAndKeepAwake", "音量与防休眠"))

        volumeSlider.cell = IslandPillSliderCell()
        volumeSlider.minValue = 0.0
        volumeSlider.maxValue = 1.0
        volumeSlider.doubleValue = 0.5
        volumeSlider.isContinuous = true
        volumeSlider.target = self
        volumeSlider.action = #selector(handleVolumeSliderChanged(_:))
        volumeSlider.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        volumeSlider.translatesAutoresizingMaskIntoConstraints = false

        // Transparent mute hit target over the embedded speaker icon on the left side of the pill slider
        muteButton.target = self
        muteButton.action = #selector(handleMuteToggle(_:))
        muteButton.image = nil
        muteButton.normalBackground = .clear
        muteButton.layer?.borderWidth = 0
        muteButton.layer?.backgroundColor = NSColor.clear.cgColor
        muteButton.translatesAutoresizingMaskIntoConstraints = false

        let sliderWrap = NSView()
        sliderWrap.translatesAutoresizingMaskIntoConstraints = false
        sliderWrap.addSubview(volumeSlider)
        sliderWrap.addSubview(muteButton)
        NSLayoutConstraint.activate([
            sliderWrap.heightAnchor.constraint(equalToConstant: 30),
            volumeSlider.leadingAnchor.constraint(equalTo: sliderWrap.leadingAnchor),
            volumeSlider.trailingAnchor.constraint(equalTo: sliderWrap.trailingAnchor),
            volumeSlider.topAnchor.constraint(equalTo: sliderWrap.topAnchor),
            volumeSlider.bottomAnchor.constraint(equalTo: sliderWrap.bottomAnchor),
            muteButton.leadingAnchor.constraint(equalTo: sliderWrap.leadingAnchor, constant: 2),
            muteButton.centerYAnchor.constraint(equalTo: sliderWrap.centerYAnchor),
            muteButton.widthAnchor.constraint(equalToConstant: 28),
            muteButton.heightAnchor.constraint(equalToConstant: 28)
        ])

        audioSection.orientation = .horizontal
        audioSection.alignment = .centerY
        audioSection.spacing = 0
        audioSection.addArrangedSubview(sliderWrap)
        sliderWrap.widthAnchor.constraint(equalTo: audioSection.widthAnchor).isActive = true

        keepAwakeButton.target = self
        keepAwakeButton.action = #selector(handleKeepAwakeToggle(_:))

        stack.addArrangedSubview(header)
        stack.addArrangedSubview(audioSection)
        stack.addArrangedSubview(keepAwakeButton)

        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -10),
            header.widthAnchor.constraint(equalTo: stack.widthAnchor),
            audioSection.widthAnchor.constraint(equalTo: stack.widthAnchor),
            keepAwakeButton.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor)
        ])
        return card
    }

    func buildTimerCard() -> IslandCardView {
        let card = IslandCardView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        let headerTitle = makeCardHeader(symbolName: "timer", title: L10n.text("island.focus.186", "专注倒计时"))

        timerCountdownLabel.font = .monospacedDigitSystemFont(ofSize: 26, weight: .bold)
        timerCountdownLabel.textColor = .white

        let timerSpacer = NSView()
        timerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let mainRow = NSStackView(views: [timerCountdownLabel, timerSpacer, timerArcGauge])
        mainRow.orientation = .horizontal
        mainRow.alignment = .centerY
        mainRow.spacing = 6

        let p5 = IslandChipButton(title: "5m", fontSize: 10, horizontalPadding: 9, height: 22, target: self, action: #selector(handlePreset5(_:)))
        let p15 = IslandChipButton(title: "15m", fontSize: 10, horizontalPadding: 9, height: 22, target: self, action: #selector(handlePreset15(_:)))
        let p25 = IslandChipButton(title: "25m", fontSize: 10, horizontalPadding: 9, height: 22, target: self, action: #selector(handlePreset25(_:)))
        timerPresetButtons = [(5, p5), (15, p15), (25, p25)]

        let controlsSpacer = NSView()
        controlsSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        timerToggleButton.target = self
        timerToggleButton.action = #selector(handleTimerToggle(_:))
        timerToggleButton.normalBackground = NSColor(white: 1.0, alpha: 0.10)

        let resetBtn = IslandIconButton(
            symbolName: "arrow.counterclockwise",
            accessibilityLabel: L10n.text("island.resetTimer", "重置计时器"),
            diameter: 24,
            pointSize: 10,
            target: self,
            action: #selector(handleTimerReset(_:))
        )

        let controlsRow = NSStackView(views: [p5, p15, p25, controlsSpacer, timerToggleButton, resetBtn])
        controlsRow.orientation = .horizontal
        controlsRow.alignment = .centerY
        controlsRow.spacing = 4

        stack.addArrangedSubview(headerTitle)
        stack.addArrangedSubview(mainRow)
        stack.addArrangedSubview(controlsRow)

        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -9),
            headerTitle.widthAnchor.constraint(equalTo: stack.widthAnchor),
            mainRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            controlsRow.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        return card
    }

    func buildCalendarCard() -> IslandCardView {
        let card = IslandCardView()
        let spacer = NSView()
        spacer.setContentHuggingPriority(.fittingSizeCompression, for: .horizontal)
        let button = IslandIconButton(
            symbolName: "chevron.right",
            accessibilityLabel: L10n.text("island.openCalendarAndCountdowns", "打开日历与日期倒计时"),
            diameter: 18,
            pointSize: 8.5,
            target: self,
            action: #selector(handleOpenCalendar(_:))
        )
        let header = NSStackView(views: [
            makeCardHeader(symbolName: "calendar", title: L10n.text("calendar.calendarAndCountdowns", "日历与倒计时")),
            spacer,
            button
        ])
        header.spacing = 4
        header.orientation = .horizontal
        header.alignment = .centerY

        calendarDateLabel.font = .monospacedDigitSystemFont(ofSize: 13.5, weight: .bold)
        calendarDateLabel.textColor = .white
        calendarDateLabel.lineBreakMode = .byTruncatingTail
        calendarDateLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        calendarHolidayPill.wantsLayer = true
        calendarHolidayPill.layer?.cornerCurve = .continuous
        calendarHolidayPill.layer?.cornerRadius = 9
        calendarHolidayPill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.09).cgColor
        calendarHolidayPill.layer?.borderWidth = 0.75
        calendarHolidayPill.layer?.borderColor = NSColor(white: 1.0, alpha: 0.13).cgColor
        calendarHolidayPill.translatesAutoresizingMaskIntoConstraints = false

        calendarHolidayLabel.font = .systemFont(ofSize: 10, weight: .medium)
        calendarHolidayLabel.textColor = IslandColors.text
        calendarHolidayLabel.lineBreakMode = .byTruncatingTail
        calendarHolidayLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        calendarHolidayLabel.translatesAutoresizingMaskIntoConstraints = false
        calendarHolidayPill.addSubview(calendarHolidayLabel)
        NSLayoutConstraint.activate([
            calendarHolidayPill.heightAnchor.constraint(equalToConstant: 19),
            calendarHolidayLabel.leadingAnchor.constraint(equalTo: calendarHolidayPill.leadingAnchor, constant: 8),
            calendarHolidayLabel.trailingAnchor.constraint(equalTo: calendarHolidayPill.trailingAnchor, constant: -8),
            calendarHolidayLabel.centerYAnchor.constraint(equalTo: calendarHolidayPill.centerYAnchor)
        ])

        func makeEventRow(dot: NSView, color: NSColor, label: NSTextField) -> NSStackView {
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 3
            dot.layer?.backgroundColor = color.cgColor
            dot.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 6),
                dot.heightAnchor.constraint(equalToConstant: 6)
            ])
            label.font = .systemFont(ofSize: 10, weight: .medium)
            label.textColor = IslandColors.mutedText
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let row = NSStackView(views: [dot, label])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 6
            return row
        }

        let eventRow1 = makeEventRow(dot: calendarEventDot1, color: IslandColors.accent, label: calendarEventLabel)
        let eventRow2 = makeEventRow(dot: calendarEventDot2, color: NSColor(srgbRed: 1.0, green: 0.65, blue: 0.22, alpha: 1), label: calendarEventLabel2)

        let stack = NSStackView(views: [header, calendarDateLabel, calendarHolidayPill, eventRow1, eventRow2])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -8),
            header.widthAnchor.constraint(equalTo: stack.widthAnchor),
            calendarDateLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            calendarHolidayPill.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor),
            eventRow1.widthAnchor.constraint(equalTo: stack.widthAnchor),
            eventRow2.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        return card
    }

    func buildLANTransferCard() -> IslandCardView {
        let card = IslandCardView()
        lanTransferToggle.target = self
        lanTransferToggle.action = #selector(handleToggleLANTransfer)
        lanTransferToggle.setAccessibilityLabel(L10n.text("island.toggleLocalNetworkFileReception", "开启或关闭局域网文件接收"))
        lanTransferQR.target = self
        lanTransferQR.action = #selector(showLANTransferQRCode)
        lanTransferCopy.target = self
        lanTransferCopy.action = #selector(copyLANTransferLink)
        for button in [lanTransferToggle, lanTransferQR, lanTransferCopy] {
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }

        let space = NSView()
        space.setContentHuggingPriority(.fittingSizeCompression, for: .horizontal)
        let header = NSStackView(views: [
            makeCardHeader(symbolName: "wifi", title: L10n.text("lanTransfer.title", "局域网传输")), space, lanTransferToggle
        ])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 5

        lanTransferStatus.font = .systemFont(ofSize: 10.5, weight: .medium)
        lanTransferStatus.lineBreakMode = .byTruncatingTail
        lanTransferStatus.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let actions = NSStackView(views: [lanTransferQR, lanTransferCopy])
        actions.orientation = .horizontal
        actions.alignment = .centerY
        actions.spacing = 5

        let stack = NSStackView(views: [header, lanTransferStatus, actions])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 7),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -6),
            header.widthAnchor.constraint(equalTo: stack.widthAnchor),
            lanTransferStatus.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        return card
    }

    func refreshLANTransferCard() {
        let state = lanTransfer.state
        lanTransferToggle.normalBackground = state.isEnabled ? IslandColors.accent.withAlphaComponent(0.26) : IslandColors.control
        lanTransferToggle.title = state.isEnabled ? L10n.text("island.off", "关闭") : L10n.text("island.enable", "开启")
        lanTransferQR.isEnabled = state.url != nil
        lanTransferCopy.isEnabled = state.url != nil
        lanTransferStatus.textColor = .lightGray
        switch state {
        case .off:
            lanTransferStatus.stringValue = L10n.text("island.off.296", "已关闭")
        case .starting:
            lanTransferStatus.stringValue = L10n.text("island.starting", "正在启动…")
        case .listening(let url):
            lanTransferStatus.stringValue = lanTransfer.lastReceivedName.map { L10n.text("island.received", "已收到  {arg1}", ["arg1": String(describing: $0)]) } ?? L10n.text("island.waitingForUploadsFromTheLocalNetwork", "等待同一网络中的设备上传")
            lanTransferStatus.textColor = .systemTeal
            if revealLANTransferLinkWhenReady {
                revealLANTransferLinkWhenReady = false
                showLANTransferLink(url)
            }
        case .failed(let message):
            lanTransferStatus.stringValue = message
            lanTransferStatus.textColor = .systemOrange
        }
        lanTransferStatus.toolTip = lanTransferStatus.stringValue
        if !state.isEnabled {
            revealLANTransferLinkWhenReady = false
            if lanTransferLinkWindow?.window?.isVisible == true { lanTransferLinkWindow?.close() }
        }
        refreshQuickToolsCard()
    }

    @objc func handleToggleLANTransfer() {
        let enabled = !lanTransfer.state.isEnabled
        revealLANTransferLinkWhenReady = enabled
        lanTransfer.setEnabled(enabled)
    }

    @objc func showLANTransferQRCode() {
        if let url = lanTransfer.state.url { showLANTransferLink(url) }
    }

    func showLANTransferLink(_ url: URL) {
        if lanTransferLinkWindow == nil { lanTransferLinkWindow = LANTransferLinkWindowController() }
        lanTransferLinkWindow?.show(url: url, from: lanTransferQR)
    }

    @objc func copyLANTransferLink() {
        if lanTransfer.copyLink() {
            ClipboardHelper.flashButton(lanTransferCopy, restoreTitle: L10n.text("lanTransfer.copyLink", "复制链接"))
        }
    }

}
