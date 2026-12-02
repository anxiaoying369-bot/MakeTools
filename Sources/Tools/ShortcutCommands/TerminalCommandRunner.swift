import AppKit
import CoreServices

enum TerminalCommandRunner {
    enum Failure: Error {
        case terminalUnavailable
        case automationDenied
        case deliveryFailed

        var message: String {
            switch self {
            case .terminalUnavailable:
                return L10n.text("shortcutCommands.terminalUnavailable", "无法打开 macOS 终端。")
            case .automationDenied:
                return L10n.text("shortcutCommands.automationDenied", "在「系统设置 → 隐私与安全性 → 自动化」中允许 MakeTools 控制终端，然后重试。")
            case .deliveryFailed:
                return L10n.text("shortcutCommands.runFailed", "终端未确认收到命令。请先在终端查看执行情况。")
            }
        }
    }

    private static let bundleID = "com.apple.Terminal"
    private static let queue = DispatchQueue(label: "com.make.MakeTools.TerminalCommands", qos: .userInitiated)

    static func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    @MainActor
    static func run(_ command: String) async throws {
        let terminal = try await openTerminal()
        let pid = terminal.processIdentifier
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    try send(command, to: pid)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        NSApp.yieldActivation(to: terminal)
        terminal.activate(from: .current, options: [])
    }

    @MainActor
    private static func openTerminal() async throws -> NSRunningApplication {
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first(where: { !$0.isTerminated }) {
            return running
        }
        let workspace = NSWorkspace.shared
        guard let url = workspace.urlForApplication(withBundleIdentifier: bundleID) else { throw Failure.terminalUnavailable }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        do {
            return try await workspace.openApplication(at: url, configuration: configuration)
        } catch {
            throw Failure.terminalUnavailable
        }
    }

    private static func send(_ command: String, to pid: pid_t) throws {
        let event = makeEvent(for: command, target: NSAppleEventDescriptor(processIdentifier: pid))
        let reply: NSAppleEventDescriptor
        do {
            reply = try event.sendEvent(options: .defaultOptions, timeout: 60)
        } catch {
            throw failure(for: (error as NSError).code)
        }
        let status = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value ?? 0
        if status != 0 { throw failure(for: Int(status)) }
    }

    static func makeEvent(for command: String, target: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        // Terminal's “do script” opens a new session when no tab is specified.
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kAECoreSuite), eventID: AEEventID(kAEDoScript),
                                           targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID),
                                           transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(NSAppleEventDescriptor(string: command), forKeyword: AEKeyword(keyDirectObject))
        return event
    }

    private static func failure(for status: Int) -> Failure {
        status == Int(errAEEventNotPermitted) ? .automationDenied : .deliveryFailed
    }
}
