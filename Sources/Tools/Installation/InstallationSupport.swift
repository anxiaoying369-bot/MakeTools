import AppKit
import Darwin
import Foundation
import ServiceManagement

/// Comparable representation of a macOS bundle version (`CFBundleShortVersionString` + `CFBundleVersion`).

public enum InstallationInspector {
    public static let appBundleName = "MakeTools.app"
    public static let appBundleIdentifier = "com.make.MakeTools"
    public static let quickLookExtensionName = "MarkdownQuickLook.appex"
    public static let quickLookExtensionIdentifier = "com.make.MakeTools.MarkdownQuickLook"
    public static let legacyAppBundleName = "MarkdownQuickLook.app"
    public static let lsregisterPath = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    /// Resolves the actual user home directory even when running inside App Sandbox.
    public static func realHomeDirectory() -> URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }

    public static func standardApplicationDirectories(
        systemApplications: URL = URL(fileURLWithPath: "/Applications", isDirectory: true),
        userApplications: URL? = nil
    ) -> [URL] {
        let resolvedUserApps = userApplications ?? realHomeDirectory().appendingPathComponent("Applications", isDirectory: true)
        return [systemApplications, resolvedUserApps]
    }

    public static func isTranslocated(bundleURL: URL) -> Bool {
        bundleURL.path.contains("/AppTranslocation/")
    }

    public static func isInsideStandardApplications(
        bundleURL: URL,
        applicationDirectories: [URL]
    ) -> Bool {
        let normalizedBundleParent = bundleURL.standardizedFileURL.resolvingSymlinksInPath().deletingLastPathComponent().path
        for directory in applicationDirectories {
            let normalizedDir = directory.standardizedFileURL.resolvingSymlinksInPath().path
            if normalizedBundleParent == normalizedDir {
                return true
            }
        }
        return false
    }

    public static func readBundleVersion(at bundleURL: URL) -> AppVersion? {
        let plistURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        guard let dict = NSDictionary(contentsOf: plistURL) as? [String: Any],
              let short = dict["CFBundleShortVersionString"] as? String else {
            return nil
        }
        let build = dict["CFBundleVersion"] as? String
        return AppVersion(shortVersion: short, buildNumber: build)
    }

    public static func readEmbeddedQuickLookExtension(in appURL: URL) -> QuickLookExtensionInfo? {
        let extURL = appURL
            .appendingPathComponent("Contents/PlugIns", isDirectory: true)
            .appendingPathComponent(quickLookExtensionName, isDirectory: true)
        let plistURL = extURL.appendingPathComponent("Contents/Info.plist")
        guard let dict = NSDictionary(contentsOf: plistURL) as? [String: Any],
              let bundleID = dict["CFBundleIdentifier"] as? String,
              let shortVersion = dict["CFBundleShortVersionString"] as? String else {
            return nil
        }
        let displayName = (dict["CFBundleDisplayName"] as? String)
            ?? (dict["CFBundleName"] as? String)
            ?? L10n.text("installation.maketoolsMarkdownPreview", "MakeTools Markdown 预览")
        let build = dict["CFBundleVersion"] as? String
        return QuickLookExtensionInfo(
            bundleIdentifier: bundleID,
            displayName: displayName,
            version: AppVersion(shortVersion: shortVersion, buildNumber: build),
            extensionURL: extURL
        )
    }

    public static func classifyInstallStatus(
        runningAppURL: URL,
        runningVersion: AppVersion,
        systemApplicationsURL: URL = URL(fileURLWithPath: "/Applications", isDirectory: true),
        userApplicationsURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> AppInstallStatus {
        let normalizedRunning = runningAppURL.standardizedFileURL.resolvingSymlinksInPath()
        let appDirs = standardApplicationDirectories(
            systemApplications: systemApplicationsURL,
            userApplications: userApplicationsURL
        )

        if isInsideStandardApplications(bundleURL: normalizedRunning, applicationDirectories: appDirs) {
            return .runningFromApplications(appURL: normalizedRunning, version: runningVersion)
        }

        for dir in appDirs {
            let candidate = dir.appendingPathComponent(appBundleName, isDirectory: true)
            if fileManager.fileExists(atPath: candidate.path) {
                let installedVersion = readBundleVersion(at: candidate) ?? AppVersion(shortVersion: "0.0.0")
                if installedVersion < runningVersion {
                    return .updateAvailable(
                        installedURL: candidate,
                        installedVersion: installedVersion,
                        runningVersion: runningVersion
                    )
                }
                return .installedSameOrNewer(
                    installedURL: candidate,
                    installedVersion: installedVersion,
                    runningVersion: runningVersion
                )
            }
        }

        if isTranslocated(bundleURL: runningAppURL) {
            return .translocated(runningVersion: runningVersion)
        }

        return .notInstalled(runningVersion: runningVersion)
    }

    public static func detectLegacyApp(
        in systemApplicationsURL: URL = URL(fileURLWithPath: "/Applications", isDirectory: true),
        fileManager: FileManager = .default
    ) -> URL? {
        let legacyURL = systemApplicationsURL.appendingPathComponent(legacyAppBundleName, isDirectory: true)
        return fileManager.fileExists(atPath: legacyURL.path) ? legacyURL : nil
    }

    public static func currentArchitectureLabel() -> String {
        #if arch(arm64)
        return L10n.text("installation.arm64AppleSilicon", "arm64（Apple 芯片）")
        #elseif arch(x86_64)
        return "x86_64（Intel）"
        #else
        return "macOS"
        #endif
    }

    public static func currentOSVersionString() -> String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }
}

/// Builds safely escaped shell commands as a fallback when users prefer Terminal or lack folder write permissions.
public enum InstallationCommandBuilder {
    public static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func terminalInstallCommand(
        sourceAppURL: URL,
        destinationDirectoryURL: URL = URL(fileURLWithPath: "/Applications", isDirectory: true)
    ) -> String {
        let destApp = destinationDirectoryURL.appendingPathComponent(InstallationInspector.appBundleName)
        let extPath = destApp
            .appendingPathComponent("Contents/PlugIns")
            .appendingPathComponent(InstallationInspector.quickLookExtensionName)
        let srcQ = shellQuote(sourceAppURL.path)
        let dstQ = shellQuote(destApp.path)
        let extQ = shellQuote(extPath.path)
        let lsrQ = shellQuote(InstallationInspector.lsregisterPath)
        let extID = InstallationInspector.quickLookExtensionIdentifier

        return [
            "rm -rf \(dstQ)",
            "cp -R \(srcQ) \(dstQ)",
            "xattr -dr com.apple.quarantine \(dstQ) 2>/dev/null || true",
            "\(lsrQ) -f -R \(dstQ)",
            "pluginkit -a \(extQ)",
            "pluginkit -e use -i \(extID)",
            "qlmanage -r",
            "qlmanage -r cache"
        ].joined(separator: " && ")
    }

    public static var quickLookVerifyCommand: String {
        "pluginkit -m -v -p com.apple.quicklook.preview | grep -i MakeTools"
    }

    public static func quarantineClearCommand(appURL: URL) -> String {
        "xattr -dr com.apple.quarantine \(shellQuote(appURL.path))"
    }
}

/// Errors that can occur when copying the application bundle into a user-authorized directory.
public enum AppBundleInstallError: LocalizedError, Equatable {
    case sourceBundleInvalid(String)
    case destinationNotDirectory(String)
    case destinationInsideSource
    case copyFailed(String)

    public var errorDescription: String? {
        switch self {
        case .sourceBundleInvalid(let path):
            return L10n.text("installation.invalidAppBundlePath", "当前应用包路径无效：{arg1}", ["arg1": String(describing: path)])
        case .destinationNotDirectory(let path):
            return L10n.text("installation.theSelectedInstallationLocationIsNotA", "所选安装位置不是有效文件夹：{arg1}", ["arg1": String(describing: path)])
        case .destinationInsideSource:
            return L10n.text("installation.theAppCannotBeInstalledInsideIts", "不能将应用安装到其自身目录内部，请选择「应用程序」文件夹。")
        case .copyFailed(let reason):
            return L10n.text("installation.couldNotCopyTheAppBundle", "复制应用包失败：{arg1}", ["arg1": String(describing: reason)])
        }
    }
}

public enum AppBundleCopyOutcome: Equatable {
    case installedFresh(destinationURL: URL)
    case replacedExisting(destinationURL: URL)
    case alreadyInPlace(destinationURL: URL)

    public var destinationURL: URL {
        switch self {
        case .installedFresh(let url), .replacedExisting(let url), .alreadyInPlace(let url):
            return url
        }
    }
}

/// Safely copies and atomically replaces `MakeTools.app` inside a user-authorized target directory.
public enum AppBundleInstaller {
    public static func install(
        sourceAppURL: URL,
        into destinationDirectoryURL: URL,
        appBundleName: String = InstallationInspector.appBundleName,
        fileManager: FileManager = .default
    ) throws -> AppBundleCopyOutcome {
        let source = sourceAppURL.standardizedFileURL.resolvingSymlinksInPath()
        let destDir = destinationDirectoryURL.standardizedFileURL.resolvingSymlinksInPath()

        var sourceIsDir: ObjCBool = false
        guard fileManager.fileExists(atPath: source.path, isDirectory: &sourceIsDir),
              sourceIsDir.boolValue,
              source.pathExtension == "app" else {
            throw AppBundleInstallError.sourceBundleInvalid(source.path)
        }

        var destIsDir: ObjCBool = false
        guard fileManager.fileExists(atPath: destDir.path, isDirectory: &destIsDir),
              destIsDir.boolValue else {
            throw AppBundleInstallError.destinationNotDirectory(destDir.path)
        }

        let destinationAppURL = destDir.appendingPathComponent(appBundleName, isDirectory: true)
        if source.path == destinationAppURL.path {
            return .alreadyInPlace(destinationURL: destinationAppURL)
        }

        let sourcePrefix = source.path.hasSuffix("/") ? source.path : source.path + "/"
        if destDir.path.hasPrefix(sourcePrefix) || destinationAppURL.path.hasPrefix(sourcePrefix) {
            throw AppBundleInstallError.destinationInsideSource
        }

        let stagingURL = destDir.appendingPathComponent(".\(appBundleName).staging-\(UUID().uuidString)", isDirectory: true)
        defer {
            if fileManager.fileExists(atPath: stagingURL.path) {
                try? fileManager.removeItem(at: stagingURL)
            }
        }

        do {
            try fileManager.copyItem(at: source, to: stagingURL)
            if fileManager.fileExists(atPath: destinationAppURL.path) {
                _ = try fileManager.replaceItemAt(
                    destinationAppURL,
                    withItemAt: stagingURL,
                    backupItemName: nil,
                    options: [.usingNewMetadataOnly]
                )
                return .replacedExisting(destinationURL: destinationAppURL)
            } else {
                try fileManager.moveItem(at: stagingURL, to: destinationAppURL)
                return .installedFresh(destinationURL: destinationAppURL)
            }
        } catch {
            throw AppBundleInstallError.copyFailed(error.localizedDescription)
        }
    }

    @discardableResult
    public static func removeLegacyAppIfPresent(
        in destinationDirectoryURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        let legacyURL = destinationDirectoryURL.appendingPathComponent(
            InstallationInspector.legacyAppBundleName,
            isDirectory: true
        )
        guard fileManager.fileExists(atPath: legacyURL.path) else { return false }
        do {
            try fileManager.removeItem(at: legacyURL)
            return true
        } catch {
            return false
        }
    }
}

/// Result of registering an app bundle and its Quick Look extension with macOS.
public struct RegistrationOutcome: Equatable {
    public let succeeded: Bool
    public let steps: [String]
    public let warning: String?
}

/// Registers and verifies the embedded Quick Look extension.
public final class InstallationService {
    public static let shared = InstallationService()

    public let preferences: InstallationPreferences

    public init(preferences: InstallationPreferences = InstallationPreferences()) {
        self.preferences = preferences
    }

    public func currentRunningAppURL() -> URL {
        Bundle.main.bundleURL
    }

    public func openExtensionsSettings() {
        if #available(macOS 15, *) {
            SMAppService.openSystemSettingsLoginItems()
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Checks the actual PlugInKit state and registers the extension if needed.
    public func registerQuickLookExtension(
        for appURL: URL,
        completion: @escaping (RegistrationOutcome) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async { [preferences] in
            let outcome = Self.performQuickLookRegistration(for: appURL, preferences: preferences)
            DispatchQueue.main.async {
                completion(outcome)
            }
        }
    }

    private static func performQuickLookRegistration(
        for appURL: URL,
        preferences: InstallationPreferences
    ) -> RegistrationOutcome {
        let extURL = appURL
            .appendingPathComponent("Contents/PlugIns", isDirectory: true)
            .appendingPathComponent(InstallationInspector.quickLookExtensionName, isDirectory: true)
            .standardizedFileURL.resolvingSymlinksInPath()
        guard FileManager.default.fileExists(atPath: extURL.path) else {
            return RegistrationOutcome(succeeded: false, steps: [], warning: L10n.text("installation.theMarkdownQuickLookExtensionIsMissing", "应用包内未找到 Markdown 快速预览扩展"))
        }

        let pluginKit = "/usr/bin/pluginkit"
        let match = ["-p", "com.apple.quicklook.preview", "-i", InstallationInspector.quickLookExtensionIdentifier]
        func isEnabled() -> Bool {
            let result = runCommand(pluginKit, arguments: ["-m", "-v"] + match)
            return result.exitCode == 0 && result.stdout.split(whereSeparator: { $0.isNewline }).contains { line in
                guard line.first == "+", let path = line.split(separator: "\t").last else { return false }
                return URL(fileURLWithPath: String(path)).standardizedFileURL.resolvingSymlinksInPath().path == extURL.path
            }
        }

        if isEnabled() {
            return RegistrationOutcome(succeeded: true, steps: [], warning: nil)
        }

        _ = runCommand(InstallationInspector.lsregisterPath, arguments: ["-f", "-R", appURL.path])
        _ = runCommand(pluginKit, arguments: ["-a", extURL.path])
        _ = runCommand(pluginKit, arguments: ["-e", "use"] + match)
        guard isEnabled() else {
            return RegistrationOutcome(succeeded: false, steps: [], warning: L10n.text("installation.theCurrentAppSMarkdownQuickLook", "系统未启用当前应用的 Markdown 快速预览扩展"))
        }

        _ = runCommand("/usr/bin/qlmanage", arguments: ["-r"])
        let version = InstallationInspector.readBundleVersion(at: appURL) ?? AppVersion(shortVersion: "1.1.0")
        preferences.recordQuickLookRegistration(appURL: appURL, version: version)
        return RegistrationOutcome(succeeded: true, steps: [L10n.text("installation.theMarkdownQuickLookExtensionIsEnabled", "已启用 Markdown 快速预览扩展")], warning: nil)
    }

    private struct CommandResult {
        let exitCode: Int32
        let stdout: String
        let stderr: String
    }

    private static func runCommand(
        _ executablePath: String,
        arguments: [String],
        timeout: TimeInterval = 10
    ) -> CommandResult {
        guard FileManager.default.isExecutableFile(atPath: executablePath) else {
            return CommandResult(exitCode: -1, stdout: "", stderr: L10n.text("installation.executableNotFound", "未找到可执行文件：{arg1}", ["arg1": String(describing: executablePath)]))
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
        } catch {
            return CommandResult(exitCode: -1, stdout: "", stderr: error.localizedDescription)
        }

        var stdoutData = Data()
        var stderrData = Data()
        let readGroup = DispatchGroup()

        readGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            readGroup.leave()
        }

        readGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            readGroup.leave()
        }

        let exitSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            exitSemaphore.signal()
        }

        if exitSemaphore.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            _ = exitSemaphore.wait(timeout: .now() + 1)
            return CommandResult(exitCode: -2, stdout: "", stderr: L10n.text("installation.commandTimedOut", "命令执行超时"))
        }

        readGroup.wait()
        return CommandResult(
            exitCode: process.terminationStatus,
            stdout: String(data: stdoutData, encoding: .utf8) ?? "",
            stderr: String(data: stderrData, encoding: .utf8) ?? ""
        )
    }
}
