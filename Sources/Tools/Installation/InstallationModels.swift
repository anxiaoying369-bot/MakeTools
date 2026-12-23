import AppKit
import Darwin
import Foundation
import ServiceManagement

/// Comparable representation of a macOS bundle version (`CFBundleShortVersionString` + `CFBundleVersion`).
public struct AppVersion: Equatable, Comparable, CustomStringConvertible {
    public let shortVersion: String
    public let buildNumber: String?

    public init(shortVersion: String, buildNumber: String? = nil) {
        let trimmedShort = shortVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        self.shortVersion = trimmedShort.isEmpty ? "0.0.0" : trimmedShort
        let trimmedBuild = buildNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.buildNumber = (trimmedBuild?.isEmpty == false) ? trimmedBuild : nil
    }

    public var displayString: String {
        if let buildNumber {
            return "v\(shortVersion) (\(buildNumber))"
        }
        return "v\(shortVersion)"
    }

    public var description: String { displayString }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let leftParts = numericComponents(of: lhs.shortVersion)
        let rightParts = numericComponents(of: rhs.shortVersion)
        let count = max(leftParts.count, rightParts.count)
        for index in 0..<count {
            let l = index < leftParts.count ? leftParts[index] : 0
            let r = index < rightParts.count ? rightParts[index] : 0
            if l != r {
                return l < r
            }
        }
        let leftSuffix = nonNumericSuffix(of: lhs.shortVersion)
        let rightSuffix = nonNumericSuffix(of: rhs.shortVersion)
        if leftSuffix != rightSuffix {
            if leftSuffix.isEmpty { return false }
            if rightSuffix.isEmpty { return true }
            return leftSuffix.localizedStandardCompare(rightSuffix) == .orderedAscending
        }
        if let lb = lhs.buildNumber, let rb = rhs.buildNumber {
            let lbParts = numericComponents(of: lb)
            let rbParts = numericComponents(of: rb)
            let bCount = max(lbParts.count, rbParts.count)
            for index in 0..<bCount {
                let l = index < lbParts.count ? lbParts[index] : 0
                let r = index < rbParts.count ? rbParts[index] : 0
                if l != r {
                    return l < r
                }
            }
            return false
        }
        return false
    }

    private static func numericComponents(of version: String) -> [Int] {
        let numericPrefix = version.prefix { $0.isNumber || $0 == "." }
        return numericPrefix.split(separator: ".").map { Int($0) ?? 0 }
    }

    private static func nonNumericSuffix(of version: String) -> String {
        String(version.drop { $0.isNumber || $0 == "." })
    }
}

/// Describes where MakeTools is currently running relative to standard macOS Applications folders.
public enum AppInstallStatus: Equatable {
    case runningFromApplications(appURL: URL, version: AppVersion)
    case updateAvailable(installedURL: URL, installedVersion: AppVersion, runningVersion: AppVersion)
    case installedSameOrNewer(installedURL: URL, installedVersion: AppVersion, runningVersion: AppVersion)
    case translocated(runningVersion: AppVersion)
    case notInstalled(runningVersion: AppVersion)

    public var isRunningFromApplications: Bool {
        if case .runningFromApplications = self { return true }
        return false
    }

    public var isInstalledInApplications: Bool {
        switch self {
        case .runningFromApplications, .updateAvailable, .installedSameOrNewer:
            return true
        case .translocated, .notInstalled:
            return false
        }
    }

    public var isInstalledAndUpToDate: Bool {
        switch self {
        case .runningFromApplications, .installedSameOrNewer:
            return true
        case .updateAvailable, .translocated, .notInstalled:
            return false
        }
    }

    public var installedAppURL: URL? {
        switch self {
        case .runningFromApplications(let url, _),
             .updateAvailable(let url, _, _),
             .installedSameOrNewer(let url, _, _):
            return url
        case .translocated, .notInstalled:
            return nil
        }
    }

    public var badgeText: String {
        switch self {
        case .runningFromApplications:
            return L10n.text("installation.installed", "已安装")
        case .updateAvailable:
            return L10n.text("installation.updateAvailable", "可更新")
        case .installedSameOrNewer:
            return L10n.text("installation.runningOutsideTheInstallationFolder", "未从安装目录启动")
        case .translocated:
            return L10n.text("installation.runningFromATranslocatedPath", "运行在隔离路径")
        case .notInstalled:
            return L10n.text("installation.notInstalled", "未安装")
        }
    }

    public var summaryText: String {
        switch self {
        case .runningFromApplications(let appURL, let version):
            return L10n.text("installation.runningFromTheInstallationLocationIsCorrect", "当前正从 {arg1} 运行 {arg2}，安装位置正常。", ["arg1": String(describing: appURL.path), "arg2": String(describing: version.displayString)])
        case .updateAvailable(let installedURL, let installedVersion, let runningVersion):
            return L10n.text("installation.anOlderVersionIsInstalledInYou", "{arg1} 中已安装旧版本 {arg2}，当前运行 {arg3}，建议一键更新。", ["arg1": String(describing: installedURL.path), "arg2": String(describing: installedVersion.displayString), "arg3": String(describing: runningVersion.displayString)])
        case .installedSameOrNewer(let installedURL, let installedVersion, _):
            return L10n.text("installation.versionAlreadyExistsInOpenTheCopy", "{arg1} 中已存在 {arg2}，但当前进程从其他位置启动，建议从「应用程序」打开。", ["arg1": String(describing: installedURL.path), "arg2": String(describing: installedVersion.displayString)])
        case .translocated:
            return L10n.text("installation.theAppIsRunningFromATemporary", "当前应用正运行在 macOS App Translocation 临时只读路径中，移入「应用程序」后才能稳定使用 Quick Look 扩展和开机自启。")
        case .notInstalled:
            return L10n.text("installation.maketoolsAppWasNotFoundInApplications", "当前未在「应用程序」中检测到 MakeTools.app。安装到 /Applications 后，Quick Look 扩展、系统启动与后续更新都会更稳定。")
        }
    }
}

public struct QuickLookExtensionInfo: Equatable {
    public let bundleIdentifier: String
    public let displayName: String
    public let version: AppVersion
    public let extensionURL: URL
}

public struct QuickLookCheckResult: Equatable {
    public let targetAppURL: URL
    public let embeddedExtension: QuickLookExtensionInfo?
    public let registeredAppURLs: [URL]
    public let lastRegisteredAt: Date?
    public let registeredForCurrentTarget: Bool

    public var hasEmbeddedExtension: Bool {
        embeddedExtension != nil
    }

    public var hasMultipleRegisteredCopies: Bool {
        let uniquePaths = Set(registeredAppURLs.map { $0.standardizedFileURL.resolvingSymlinksInPath().path })
        return uniquePaths.count > 1
    }

    public var badgeText: String {
        guard hasEmbeddedExtension else { return L10n.text("installation.extensionMissing", "缺少扩展") }
        return registeredForCurrentTarget ? L10n.text("installation.registrationSubmitted", "已提交注册") : L10n.text("installation.registrationPending", "待注册")
    }
}

public enum LoginItemState: Equatable {
    case enabled
    case requiresApproval
    case notRegistered
    case notFound

    public var badgeText: String {
        switch self {
        case .enabled: return L10n.text("installation.enabled", "已开启")
        case .requiresApproval: return L10n.text("installation.systemApprovalRequired", "需系统批准")
        case .notRegistered: return L10n.text("installation.disabled", "未开启")
        case .notFound: return L10n.text("installation.installFirst", "需先安装")
        }
    }

    public var detailText: String {
        switch self {
        case .enabled:
            return L10n.text("installation.maketoolsIsALoginItemAndWill", "MakeTools 已加入系统登录项，开机登录后会自动启动。")
        case .requiresApproval:
            return L10n.text("installation.launchAtLoginWasRequestedAllowMaketools", "已请求开机自启，请前往「系统设置 → 通用 → 登录项与扩展」允许 MakeTools。")
        case .notRegistered:
            return L10n.text("installation.launchAtLoginIsCurrentlyOffUse", "当前未启用开机自动启动，可随时通过下方开关开启。")
        case .notFound:
            return L10n.text("installation.installMaketoolsAndLaunchItFromApplications", "请先将 MakeTools 安装并从「应用程序」启动，再开启开机自动启动。")
        }
    }
}

public struct InstallationProgressSummary: Equatable {
    public let completedSteps: Int
    public let totalSteps: Int
    public let isCoreReady: Bool

    public var fraction: Double {
        guard totalSteps > 0 else { return 1 }
        return Double(completedSteps) / Double(totalSteps)
    }

    public var title: String {
        if completedSteps >= totalSteps {
            return L10n.text("installation.allRecommendedSetupStepsAreComplete", "所有推荐安装步骤已就绪")
        }
        return L10n.text("installation.setupStepsCompleted", "已完成 {arg1} / {arg2} 项核心准备", ["arg1": String(describing: completedSteps), "arg2": String(describing: totalSteps)])
    }
}

public struct InstallationSnapshot: Equatable {
    public let runningAppURL: URL
    public let runningVersion: AppVersion
    public let osVersion: String
    public let architecture: String
    public let installStatus: AppInstallStatus
    public let legacyAppURL: URL?
    public let quickLook: QuickLookCheckResult
    public let loginItemState: LoginItemState
    public let dynamicIslandEnabled: Bool

    public var progress: InstallationProgressSummary {
        var done = 0
        let total = 3
        if installStatus.isRunningFromApplications { done += 1 }
        if quickLook.hasEmbeddedExtension && quickLook.registeredForCurrentTarget { done += 1 }
        if dynamicIslandEnabled { done += 1 }
        let coreReady = installStatus.isRunningFromApplications && quickLook.hasEmbeddedExtension
        return InstallationProgressSummary(completedSteps: done, totalSteps: total, isCoreReady: coreReady)
    }
}

/// Persistent preferences for the onboarding & installation page.
public struct InstallationPreferences {
    private enum Key {
        static let dismissedOnboardingVersion = "MakeTools.Installation.dismissedOnboardingVersion"
        static let lastRegisteredAppPath = "MakeTools.Installation.lastRegisteredAppPath"
        static let lastRegisteredVersion = "MakeTools.Installation.lastRegisteredVersion"
        static let lastRegisteredTimestamp = "MakeTools.Installation.lastRegisteredTimestamp"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var dismissedOnboardingVersion: String? {
        get { defaults.string(forKey: Key.dismissedOnboardingVersion) }
        nonmutating set {
            if let newValue {
                defaults.set(newValue, forKey: Key.dismissedOnboardingVersion)
            } else {
                defaults.removeObject(forKey: Key.dismissedOnboardingVersion)
            }
        }
    }

    public var lastRegisteredAppPath: String? {
        defaults.string(forKey: Key.lastRegisteredAppPath)
    }

    public var lastRegisteredVersion: String? {
        defaults.string(forKey: Key.lastRegisteredVersion)
    }

    public var lastRegisteredAt: Date? {
        let interval = defaults.double(forKey: Key.lastRegisteredTimestamp)
        return interval > 0 ? Date(timeIntervalSince1970: interval) : nil
    }

    public func markOnboardingCompleted(for version: AppVersion) {
        dismissedOnboardingVersion = version.shortVersion
    }

    public func recordQuickLookRegistration(appURL: URL, version: AppVersion, at date: Date = Date()) {
        let normalized = appURL.standardizedFileURL.resolvingSymlinksInPath().path
        defaults.set(normalized, forKey: Key.lastRegisteredAppPath)
        defaults.set(version.displayString, forKey: Key.lastRegisteredVersion)
        defaults.set(date.timeIntervalSince1970, forKey: Key.lastRegisteredTimestamp)
    }

    public func isQuickLookRegistered(for appURL: URL, version: AppVersion) -> Bool {
        let normalized = appURL.standardizedFileURL.resolvingSymlinksInPath().path
        return lastRegisteredAppPath == normalized && lastRegisteredVersion == version.displayString
    }

    /// Opens the installation page automatically on launch when the app is not yet running from Applications
    /// and the user has not dismissed onboarding for the current version.
    public func shouldOpenOnLaunch(installStatus: AppInstallStatus, runningVersion: AppVersion) -> Bool {
        guard !installStatus.isRunningFromApplications else { return false }
        return dismissedOnboardingVersion != runningVersion.shortVersion
    }
}

/// Pure helpers for classifying install status, reading bundle metadata, and generating shell fallback commands.
