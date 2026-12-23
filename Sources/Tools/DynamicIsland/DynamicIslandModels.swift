import AppKit
import AudioToolbox
import CoreAudio
import Darwin
import Foundation
import IOKit.ps
import IOKit.pwr_mgt
import UniformTypeIdentifiers

/// Individual toggleable feature modules inside the Dynamic Island.
public enum DynamicIslandFeature: String, CaseIterable {
    case systemMonitor
    case downloadSpeed
    case uploadSpeed
    case audioControl
    case focusTimer
    case fileShelf
    case keepAwake
    case clipboardHistory
    case batteryAlerts
    case calendarCountdown
    case webBookmarks
    case lanTransfer
    case shortcutCommands
    case serverConnections

    public var title: String {
        switch self {
        case .systemMonitor: return L10n.text("island.performanceMonitorCpuMemory", "性能监控（CPU / 内存）")
        case .downloadSpeed: return L10n.text("island.downloadSpeed", "下行网速")
        case .uploadSpeed: return L10n.text("island.uploadSpeed", "上行网速")
        case .audioControl: return L10n.text("island.volumeControlAndAlerts", "音量控制与 HUD 提醒")
        case .focusTimer: return L10n.text("island.focusTimer", "专注倒计时")
        case .fileShelf: return L10n.text("island.fileShelfAndAirdrop", "文件暂存架与隔空投送")
        case .keepAwake: return L10n.text("island.keepAwake", "屏幕防休眠（咖啡因）")
        case .clipboardHistory: return L10n.text("island.clipboardHistoryAndCopyFeedback", "剪贴板历史与复制提示")
        case .batteryAlerts: return L10n.text("island.batteryAndPowerAlerts", "电池充放电与低电量提醒")
        case .calendarCountdown: return L10n.text("calendar.calendarAndCountdowns", "日历与日期倒计时")
        case .webBookmarks: return L10n.text("island.webBookmarks", "网络书签")
        case .lanTransfer: return L10n.text("island.localNetworkTransferCard", "局域网传输卡片")
        case .shortcutCommands: return L10n.text("shortcutCommands.title", "快捷命令")
        case .serverConnections: return L10n.text("serverConnections.title", "连接服务器")
        }
    }

    public var subtitle: String {
        switch self {
        case .systemMonitor: return L10n.text("island.showCpuUsageMemoryUsageAndProgress", "实时显示 CPU 负载、内存占用及进度条")
        case .downloadSpeed: return L10n.text("island.showLiveDownloadSpeedInTheExpanded", "在展开面板显示实时下载速度")
        case .uploadSpeed: return L10n.text("island.showLiveUploadSpeedInTheExpanded", "在展开面板显示实时上传速度")
        case .audioControl: return L10n.text("island.adjustVolumeMuteAudioAndShowVolume", "支持音量调节、一键静音及音量变动灵动提示")
        case .focusTimer: return L10n.text("island.useTheFocusTimerAndSeeIt", "内置番茄钟倒计时，收起后仍在顶部持续显示")
        case .fileShelf: return L10n.text("island.stageFilesInAGridOpenThe", "九宫格多文件暂存，拖动文件自动弹出，支持点选/拖出/隔空投送")
        case .keepAwake: return L10n.text("island.preventAutomaticSleepDuringPresentationsOrLong", "一键阻止 Mac 自动息屏与休眠，适合演示或长时间下载")
        case .clipboardHistory: return L10n.text("island.keepTheLastEightTextEntriesAnd", "记录最近 8 条复制内容并支持历史切换与一键恢复")
        case .batteryAlerts: return L10n.text("island.showANotificationWhenPowerChangesOr", "接入/断开电源或电量低于 20% 时在灵动岛弹出提示")
        case .calendarCountdown: return L10n.text("island.browseTheCalendarAndSeeDaysRemaining", "浏览月历，查看事件还剩几天或已过去几天")
        case .webBookmarks: return L10n.text("island.saveFrequentlyUsedWebsitesAndOpenThem", "保存常用网页并用默认浏览器打开")
        case .lanTransfer: return L10n.text("island.startReceivingFilesShowAQrCode", "在展开面板开启接收、查看二维码或复制上传链接")
        case .shortcutCommands: return L10n.text("shortcutCommands.subtitle", "在终端运行已保存的命令")
        case .serverConnections: return L10n.text("serverConnections.islandSubtitle", "从展开面板打开 SSH 连接")
        }
    }

    public var symbolName: String {
        switch self {
        case .systemMonitor: return "cpu"
        case .downloadSpeed: return "arrow.down"
        case .uploadSpeed: return "arrow.up"
        case .audioControl: return "speaker.wave.2.fill"
        case .focusTimer: return "timer"
        case .fileShelf: return "tray.and.arrow.down.fill"
        case .keepAwake: return "cup.and.saucer.fill"
        case .clipboardHistory: return "doc.on.clipboard.fill"
        case .batteryAlerts: return "battery.100.bolt"
        case .calendarCountdown: return "calendar"
        case .webBookmarks: return "bookmark"
        case .lanTransfer: return "wifi"
        case .shortcutCommands: return "terminal"
        case .serverConnections: return "server.rack"
        }
    }

    public var defaultEnabled: Bool { true }

    func initialEnabled(in defaults: UserDefaults, keyPrefix: String) -> Bool {
        let key = keyPrefix + rawValue
        if let value = defaults.object(forKey: key) as? Bool { return value }
        let legacy = (self == .downloadSpeed || self == .uploadSpeed)
            ? defaults.object(forKey: keyPrefix + "networkSpeed") as? Bool : nil
        let enabled = legacy ?? defaultEnabled
        defaults.set(enabled, forKey: key)
        return enabled
    }
}

/// Display style for the floating Dynamic Island overlay.
public enum DynamicIslandStyle: Int, CaseIterable {
    case auto = 0
    case notch = 1
    case floatingPill = 2

    public var displayTitle: String {
        switch self {
        case .auto: return L10n.text("island.automatic", "自动适配")
        case .notch: return L10n.text("island.notchAligned", "贴顶刘海")
        case .floatingPill: return L10n.text("island.floatingPill", "悬浮胶囊")
        }
    }
}

enum DynamicIslandMaterial: String, CaseIterable {
    case midnight
    case frostedGlass
    case graphite
    case warmAmber

    var title: String {
        switch self {
        case .midnight: return L10n.text("island.material.midnight", "午夜蓝")
        case .frostedGlass: return L10n.text("island.material.frostedGlass", "磨砂玻璃")
        case .graphite: return L10n.text("island.material.graphite", "石墨灰")
        case .warmAmber: return L10n.text("island.material.warmAmber", "暖琥珀")
        }
    }

    var usesBackdrop: Bool { self == .frostedGlass }

    static func restored(_ stored: String?) -> Self {
        stored.flatMap(Self.init(rawValue:)) ?? .midnight
    }
}

public enum IslandExpandedLayout: String, CaseIterable {
    case bento
    case shelfRight
    case shelfLeft
    case grid

    var title: String {
        switch self {
        case .bento: return L10n.text("island.bentoControlCenter", "Bento 控制中心")
        case .shelfRight: return L10n.text("island.shelfOnRight", "暂存架靠右")
        case .shelfLeft: return L10n.text("island.shelfOnLeft", "暂存架靠左")
        case .grid: return L10n.text("island.twoColumnGrid", "双列网格")
        }
    }

    static let spacing: CGFloat = 8
    static let bentoSpacing: CGFloat = 10
    static let compactSpacing: CGFloat = 7
    static let minimumCompactHeight: CGFloat = 72
    static let cardHeight: CGFloat = 106
    static let bentoCardHeight: CGFloat = 136
    static let bentoWidth: CGFloat = 640
    static let shelfHeight: CGFloat = 230
    static let maximumViewportHeight: CGFloat = 352

    func bodySize(cardCount: Int, hasShelf: Bool) -> NSSize {
        guard cardCount > 0 else { return NSSize(width: 360, height: 0) }
        if self == .bento {
            let columns = min(3, cardCount)
            let rows = (cardCount + 2) / 3
            let height = CGFloat(rows) * Self.bentoCardHeight + CGFloat(rows - 1) * Self.bentoSpacing
            let width: CGFloat = columns == 3 ? Self.bentoWidth : (columns == 2 ? 456 : 360)
            return NSSize(width: width, height: height)
        }
        if usesGrid(cardCount: cardCount, hasShelf: hasShelf) {
            let rows = (cardCount + 1) / 2
            let standardHeight = CGFloat(rows) * Self.cardHeight + CGFloat(rows - 1) * Self.spacing
            let extraHeight = hasShelf ? Self.shelfHeight - Self.cardHeight : 0
            return NSSize(width: cardCount > 1 ? 512 : 360, height: standardHeight + extraHeight)
        }
        if hasShelf {
            let compactCount = CGFloat(cardCount - 1)
            let compactHeight = compactCount * Self.minimumCompactHeight
                + max(0, compactCount - 1) * Self.compactSpacing
            return NSSize(width: cardCount > 1 ? 512 : 360, height: max(Self.shelfHeight, compactHeight))
        }
        return NSSize(width: 456, height: Self.cardHeight)
    }

    func usesGrid(cardCount: Int, hasShelf: Bool) -> Bool {
        self == .grid || self == .bento || (!hasShelf && cardCount > 2)
    }

    func gridRows(for cards: [IslandExpandedCard]) -> [[IslandExpandedCard]] {
        let step = self == .bento ? 3 : 2
        return stride(from: 0, to: cards.count, by: step).map { start in
            Array(cards[start..<min(start + step, cards.count)])
        }
    }
}

enum IslandExpandedCard: String, CaseIterable {
    case performance
    case audio
    case focus
    case serverConnections
    case shelf
    case calendar
    case bookmarks
    case lanTransfer
    case shortcutCommands

    var title: String {
        switch self {
        case .performance: return L10n.text("island.performanceAndNetwork", "性能与网速")
        case .audio: return L10n.text("island.audioAndKeepAwake", "音频与防休眠")
        case .focus: return L10n.text("island.focus.186", "专注")
        case .shelf: return L10n.text("island.shelf", "暂存架")
        case .calendar: return L10n.text("calendar.calendar", "日历")
        case .bookmarks: return L10n.text("island.webBookmarks", "网络书签")
        case .lanTransfer: return L10n.text("lanTransfer.title", "局域网传输")
        case .shortcutCommands: return L10n.text("shortcutCommands.title", "快捷命令")
        case .serverConnections: return L10n.text("serverConnections.title", "连接服务器")
        }
    }

    static func moving(_ card: Self, onto target: Self, in order: [Self]) -> [Self] {
        guard card != target, let source = order.firstIndex(of: card),
              let destination = order.firstIndex(of: target) else { return order }
        var result = order
        result.remove(at: source)
        result.insert(card, at: destination)
        return result
    }

    static func restoredOrder(from rawValues: [String]) -> [Self] {
        var seen = Set<Self>()
        let saved = rawValues.compactMap(Self.init(rawValue:)).filter { seen.insert($0).inserted }
        return saved + allCases.filter { !seen.contains($0) }
    }
}

struct IslandLayoutDraft: Equatable {
    var layout: IslandExpandedLayout
    var order: [IslandExpandedCard]
    var hidden: Set<IslandExpandedCard>

    static let defaults = IslandLayoutDraft(layout: .shelfRight, order: IslandExpandedCard.allCases, hidden: [])

    func visible(in enabled: Set<IslandExpandedCard>) -> [IslandExpandedCard] {
        order.filter { enabled.contains($0) && !hidden.contains($0) }
    }

    func movable(in enabled: Set<IslandExpandedCard>) -> [IslandExpandedCard] {
        visible(in: enabled).filter { layout == .grid || layout == .bento || $0 != .shelf }
    }

    mutating func place(_ card: IslandExpandedCard, nextTo target: IslandExpandedCard? = nil, after: Bool = false) {
        hidden.remove(card)
        guard card != target else { return }
        order.removeAll { $0 == card }
        let index = target.flatMap { order.firstIndex(of: $0) }.map { $0 + (after ? 1 : 0) } ?? order.endIndex
        order.insert(card, at: index)
    }

    mutating func move(_ card: IslandExpandedCard, by offset: Int, enabled: Set<IslandExpandedCard>) {
        let movable = movable(in: enabled)
        guard let source = movable.firstIndex(of: card), movable.indices.contains(source + offset) else { return }
        place(card, nextTo: movable[source + offset], after: offset > 0)
    }
}

/// Metrics that can be independently toggled for display on the collapsed Dynamic Island bar.
public enum CollapsedMetricItem: String, CaseIterable {
    case cpu
    case memory
    case downloadSpeed
    case uploadSpeed
    case battery
    case volume
    case clock

    public var displayTitle: String {
        switch self {
        case .cpu: return "CPU"
        case .memory: return L10n.text("island.memory", "内存")
        case .downloadSpeed: return L10n.text("island.downloadSpeed", "下行网速")
        case .uploadSpeed: return L10n.text("island.uploadSpeed", "上行网速")
        case .battery: return L10n.text("island.battery", "电量")
        case .volume: return L10n.text("island.volume", "音量")
        case .clock: return L10n.text("island.time", "时间")
        }
    }

    public var defaultEnabled: Bool {
        self == .cpu || self == .downloadSpeed || self == .uploadSpeed
    }

    static func restoredSelection(from stored: [String]?) -> Set<Self> {
        guard let stored else { return Set(allCases.filter(\.defaultEnabled)) }
        var selection = Set(stored.compactMap(Self.init(rawValue:)))
        if stored.contains("networkSpeed") {
            selection.formUnion([.downloadSpeed, .uploadSpeed])
        }
        return selection
    }
}

struct CollapsedMetricRotation {
    static let interval: TimeInterval = 3

    var startedAt: TimeInterval = ProcessInfo.processInfo.systemUptime

    func current(in metrics: [CollapsedMetricItem], uptime: TimeInterval) -> CollapsedMetricItem? {
        guard metrics.count > 1 else { return metrics.first }
        let elapsed = max(0, uptime - startedAt)
        let cycle = Self.interval * Double(metrics.count)
        let offset = elapsed.truncatingRemainder(dividingBy: cycle)
        return metrics[Int(offset / Self.interval)]
    }
}

/// Classification of staged shelf files for thumbnail/snippet preview rendering.
public enum ShelfFileKind: Equatable {
    case image
    case text
    case other
}

/// Helper for classifying staged files and reading safe text snippet previews.
public enum ShelfPreviewHelper {
    private static let textExtensions: Set<String> = [
        "md", "markdown", "mdown", "mkd", "mdx", "txt", "log", "rtf",
        "swift", "py", "js", "jsx", "ts", "tsx", "json", "yml", "yaml",
        "sh", "bash", "zsh", "html", "htm", "css", "scss", "csv", "xml",
        "toml", "ini", "conf", "c", "h", "cpp", "hpp", "m", "mm", "go",
        "rs", "java", "kt", "rb", "php", "sql", "plist"
    ]

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tiff", "tif", "bmp", "icns", "svg"
    ]

    public static func classify(url: URL) -> ShelfFileKind {
        let name = url.lastPathComponent.lowercased()
        if name == "makefile" || name == "dockerfile" || name == "readme" || name == "license" {
            return .text
        }
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) {
            return .image
        }
        if textExtensions.contains(ext) {
            return .text
        }
        if !ext.isEmpty, let ut = UTType(filenameExtension: ext) {
            if ut.conforms(to: .image) {
                return .image
            }
            if ut.conforms(to: .text) || ut.conforms(to: .sourceCode) || ut.conforms(to: .json) || ut.conforms(to: .xml) {
                return .text
            }
        }
        return .other
    }

    public static func readTextSnippet(
        from url: URL,
        maxBytes: Int = 1024,
        maxLines: Int = 4,
        maxChars: Int = 120
    ) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return nil
        }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maxBytes), !data.isEmpty else {
            return nil
        }
        guard let raw = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) else {
            return nil
        }
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else {
            return nil
        }
        let joined = lines.prefix(maxLines).joined(separator: "\n")
        if joined.count > maxChars {
            return String(joined.prefix(maxChars)) + "…"
        }
        return joined
    }
}

/// Visual state of the Dynamic Island overlay.
struct IslandFileDragGesture {
    private var pasteboardChangeCount: Int?

    mutating func mouseDown(pasteboardChangeCount: Int) {
        self.pasteboardChangeCount = pasteboardChangeCount
    }

    mutating func mouseUp() {
        pasteboardChangeCount = nil
    }

    mutating func detectsFileDrag(
        pasteboardChangeCount currentCount: Int,
        leftButtonPressed: Bool,
        hasFileURLs: @autoclosure () -> Bool
    ) -> Bool {
        guard leftButtonPressed, let previousCount = pasteboardChangeCount,
              previousCount != currentCount else { return false }
        pasteboardChangeCount = currentCount
        return hasFileURLs()
    }
}

public enum DynamicIslandState: Equatable {
    case collapsed
    case hud(title: String, detail: String, symbolName: String, progress: Double? = nil)
    case expanded
}

/// Real-time hardware, network, and audio telemetry snapshot.
