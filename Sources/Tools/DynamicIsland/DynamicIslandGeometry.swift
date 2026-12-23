import AppKit
import Foundation

public struct SystemSnapshot: Equatable {
    public let cpuUsage: Double
    public let memoryUsedBytes: UInt64
    public let memoryTotalBytes: UInt64
    public let memoryUsage: Double
    public let batteryPercent: Int?
    public let isCharging: Bool
    public let downloadBytesPerSec: Double
    public let uploadBytesPerSec: Double
    public let volume: Float?
    public let isMuted: Bool

    public init(
        cpuUsage: Double,
        memoryUsedBytes: UInt64,
        memoryTotalBytes: UInt64,
        memoryUsage: Double,
        batteryPercent: Int?,
        isCharging: Bool,
        downloadBytesPerSec: Double = 0,
        uploadBytesPerSec: Double = 0,
        volume: Float? = nil,
        isMuted: Bool = false
    ) {
        self.cpuUsage = min(1.0, max(0.0, cpuUsage))
        self.memoryUsedBytes = memoryUsedBytes
        self.memoryTotalBytes = memoryTotalBytes
        self.memoryUsage = min(1.0, max(0.0, memoryUsage))
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
        self.downloadBytesPerSec = max(0, downloadBytesPerSec)
        self.uploadBytesPerSec = max(0, uploadBytesPerSec)
        self.volume = volume.map { min(1.0, max(0.0, $0)) }
        self.isMuted = isMuted
    }

    public var cpuPercentInt: Int {
        Int((cpuUsage * 100).rounded())
    }

    public var memoryPercentInt: Int {
        Int((memoryUsage * 100).rounded())
    }

    public var volumePercentInt: Int? {
        volume.map { Int(($0 * 100).rounded()) }
    }

    public var formattedMemory: String {
        let usedGB = Double(memoryUsedBytes) / 1_073_741_824.0
        let totalGB = Double(memoryTotalBytes) / 1_073_741_824.0
        return String(format: "%.1f / %.0f GB", usedGB, totalGB)
    }

    public static func formatSpeed(_ bytesPerSec: Double) -> String {
        let clamped = max(0, bytesPerSec)
        if clamped < 1024 {
            return "\(Int(clamped.rounded())) B/s"
        }
        let kb = clamped / 1024.0
        if kb < 1024 {
            return String(format: "%.0f KB/s", kb)
        }
        let mb = kb / 1024.0
        if mb < 100 {
            return String(format: "%.1f MB/s", mb)
        }
        return String(format: "%.0f MB/s", mb)
    }

    private static let compactClockFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt
    }()

    public static func formatCompactSpeed(_ bytesPerSec: Double) -> String {
        let clamped = max(0, bytesPerSec)
        if clamped < 1024 {
            return "\(Int(clamped.rounded()))B"
        }
        let kb = clamped / 1024.0
        if kb < 1024 {
            return String(format: "%.0fK", kb)
        }
        let mb = kb / 1024.0
        if mb < 100 {
            return String(format: "%.1fM", mb)
        }
        return String(format: "%.0fM", mb)
    }

    public func formatCollapsedMetric(_ item: CollapsedMetricItem, now: Date = Date()) -> String {
        switch item {
        case .cpu:
            return "CPU \(cpuPercentInt)%"
        case .memory:
            return L10n.text("island.memory.197", "内存 {arg1}%", ["arg1": String(describing: memoryPercentInt)])
        case .downloadSpeed:
            return "↓\(Self.formatCompactSpeed(downloadBytesPerSec))"
        case .uploadSpeed:
            return "↑\(Self.formatCompactSpeed(uploadBytesPerSec))"
        case .battery:
            if let pct = batteryPercent {
                return "\(isCharging ? "⚡" : "")\(pct)%"
            }
            return "AC"
        case .volume:
            if isMuted { return L10n.text("island.muted.198", "静音") }
            if let pct = volumePercentInt { return L10n.text("island.volume.199", "音量 {arg1}%", ["arg1": String(describing: pct)]) }
            return L10n.text("island.volume.200", "音量 --")
        case .clock:
            return Self.compactClockFormatter.string(from: now)
        }
    }

    public static let empty = SystemSnapshot(
        cpuUsage: 0,
        memoryUsedBytes: 0,
        memoryTotalBytes: ProcessInfo.processInfo.physicalMemory,
        memoryUsage: 0,
        batteryPercent: nil,
        isCharging: false
    )
}

/// Computed screen geometry and corner styling for the Dynamic Island panel.
public struct IslandGeometry: Equatable {
    static let hudRowHeight: CGFloat = 44
    static let collapsedCountdownCardHeight: CGFloat = 44
    static let collapsedCountdownCardGap: CGFloat = 6

    public let panelFrame: NSRect
    public let pillRect: NSRect
    let collapsedCountdownCardRect: NSRect?
    let collapsedShelfRect: NSRect?
    public let pillSize: NSSize
    public let cornerRadius: CGFloat
    public let earRadius: CGFloat
    public let isTopAttached: Bool
    public let notchReservedWidth: CGFloat
    let hudContentTopInset: CGFloat
    let expandedContentTopInset: CGFloat

    /// Returns the effective hardware notch width in points when attached to a notched screen.
    public static func effectiveNotchWidth(safeAreaTop: CGFloat, detectedNotchWidth: CGFloat?) -> CGFloat {
        guard safeAreaTop > 0 else { return 0 }
        if let detected = detectedNotchWidth, detected > 20 {
            return detected
        }
        return 192
    }

    public static func compute(
        screenFrame: NSRect,
        safeAreaTop: CGFloat,
        notchWidth: CGFloat?,
        style: DynamicIslandStyle,
        state: DynamicIslandState,
        expandedCardCount: Int = 4,
        hasFileShelf: Bool = true,
        showFooter: Bool = true,
        collapsedDesiredWidth: CGFloat? = nil,
        expandedLayout: IslandExpandedLayout = .shelfRight,
        floatingTopInset: CGFloat = 0,
        expandedBottomInset: CGFloat = 0,
        collapsedFileCount: Int = 0,
        collapsedCountdownWidth: CGFloat? = nil
    ) -> IslandGeometry {
        let attached = (style != .floatingPill)
        let earRadius: CGFloat = attached ? 10 : 0
        let padX: CGFloat = 16 + earRadius
        let padBottom: CGFloat = (state == .expanded) ? 22 : 8
        let safeTop = ceil(max(0, safeAreaTop))
        let padTop: CGFloat = attached ? 0 : 4
        let panelTop = screenFrame.maxY - (attached ? 0 : max(safeTop, floatingTopInset))
        var hudContentTopInset: CGFloat = 0
        var expandedContentTopInset: CGFloat = 0

        let rawNotch = attached ? effectiveNotchWidth(safeAreaTop: safeAreaTop, detectedNotchWidth: notchWidth) : 0
        let notchReserved: CGFloat = (state == .collapsed && rawNotch > 0) ? (rawNotch + 12) : 0
        let maxCollapsed = min(680, max(240, screenFrame.width - 80))

        var pillWidth: CGFloat
        let pillHeight: CGFloat

        switch state {
        case .collapsed:
            let baseMin: CGFloat = notchReserved > 0 ? max(notchReserved + 96, 280) : 136
            let target = collapsedDesiredWidth ?? 196
            pillWidth = max(baseMin, min(target, maxCollapsed))
            pillHeight = attached ? max(safeAreaTop, 28) : 28
        case .hud:
            if attached && safeTop > 0 {
                hudContentTopInset = safeTop + 2
            }
            pillWidth = 308
            pillHeight = hudContentTopInset + hudRowHeight
        case .expanded:
            if attached && safeTop > 0 {
                expandedContentTopInset = safeTop
            }
            let bodySize = expandedLayout.bodySize(cardCount: expandedCardCount, hasShelf: hasFileShelf)
            pillWidth = bodySize.width
            let footerHeight: CGFloat = showFooter ? 30 : 0
            let chromeHeight = expandedContentTopInset + 12 + 24 + (bodySize.height > 0 ? 8.0 : 0) + footerHeight + 12
            let availableHeight = max(0, panelTop - screenFrame.minY - expandedBottomInset - padTop - padBottom - chromeHeight)
            let viewportHeight = min(bodySize.height, IslandExpandedLayout.maximumViewportHeight, availableHeight)
            pillHeight = chromeHeight + viewportHeight
        }

        let maxSubWidth = max(160, screenFrame.width - 48)
        pillWidth = min(pillWidth, maxSubWidth)

        let showCountdown = state == .collapsed && (collapsedCountdownWidth ?? 0) > 0
        let countdownHeight: CGFloat = showCountdown ? collapsedCountdownCardHeight : 0
        let countdownGap: CGFloat = showCountdown ? collapsedCountdownCardGap : 0
        let countdownWidth: CGFloat = showCountdown
            ? min(max(240, collapsedCountdownWidth ?? 280), min(328, maxSubWidth))
            : 0

        let fileCount = state == .collapsed ? min(9, max(0, collapsedFileCount)) : 0
        let shelfHeight: CGFloat = fileCount > 0 ? 38 : 0
        let shelfGap: CGFloat = fileCount > 0 ? 5 : 0
        let shelfWidth = fileCount > 0 ? min(CGFloat(fileCount) * 42 + 12, maxSubWidth) : 0

        let panelWidth = max(pillWidth, countdownWidth, shelfWidth) + padX * 2
        let panelHeight = pillHeight + padTop + padBottom + countdownHeight + countdownGap + shelfHeight + shelfGap

        let panelX = round(screenFrame.midX - panelWidth / 2.0)
        let panelY = floor(panelTop - panelHeight)

        let shelfRect = fileCount > 0
            ? NSRect(x: (panelWidth - shelfWidth) / 2, y: padBottom, width: shelfWidth, height: shelfHeight)
            : nil
        let countdownRect = showCountdown
            ? NSRect(x: (panelWidth - countdownWidth) / 2, y: padBottom + shelfHeight + shelfGap,
                     width: countdownWidth, height: countdownHeight)
            : nil
        let pillRect = NSRect(
            x: (panelWidth - pillWidth) / 2,
            y: padBottom + shelfHeight + shelfGap + countdownHeight + countdownGap,
            width: pillWidth,
            height: pillHeight
        )

        let cornerRadius: CGFloat
        if case .expanded = state {
            cornerRadius = 24
        } else if case .hud = state {
            cornerRadius = attached ? 16 : pillHeight / 2.0
        } else {
            cornerRadius = attached ? 13 : pillHeight / 2.0
        }

        return IslandGeometry(
            panelFrame: NSRect(x: panelX, y: panelY, width: panelWidth, height: panelHeight),
            pillRect: pillRect,
            collapsedCountdownCardRect: countdownRect,
            collapsedShelfRect: shelfRect,
            pillSize: NSSize(width: pillWidth, height: pillHeight),
            cornerRadius: cornerRadius,
            earRadius: earRadius,
            isTopAttached: attached,
            notchReservedWidth: notchReserved,
            hudContentTopInset: hudContentTopInset,
            expandedContentTopInset: expandedContentTopInset
        )
    }

    func interactionRect(for visiblePill: NSRect) -> NSRect {
        visiblePill.insetBy(dx: -earRadius, dy: 0)
    }

    /// Estimates the hardware camera notch width when running on a notched Mac display.
    public static func detectNotchWidth(for screen: NSScreen) -> CGFloat? {
        guard screen.safeAreaInsets.top > 0,
              let leftRect = screen.auxiliaryTopLeftArea,
              let rightRect = screen.auxiliaryTopRightArea else {
            return nil
        }
        let gap = rightRect.minX - leftRect.maxX
        return gap > 20 ? gap : nil
    }
}

/// CoreAudio helper for reading and controlling default system output volume & mute.
