import AppKit
import Foundation

private var totalAssertions = 0
private var failedAssertions = 0

func check(_ condition: Bool, _ message: String, file: String = #fileID, line: Int = #line) {
    totalAssertions += 1
    if !condition {
        failedAssertions += 1
        fputs("FAIL [\(file):\(line)] \(message)\n", stderr)
    }
}

@main
struct DynamicIslandTests {
    static func main() {
        testNotchGeometry()
        testNonNotchGeometry()
        testHUDSafeArea()
        testAdaptiveExpandedGeometry()
        testCustomExpandedLayout()
        testExpandedInteractionRect()
        testCalendarCountdown()
        testSystemCalendarDates()
        testWebBookmarks()
        testHolidayDataAndLunarCalendar()
        testFileDragGesture()
        testSpeedFormattingAndFeatures()
        testCollapsedCustomizationAndShelfPreview()
        testCollapsedMetricRotation()
        testNetworkSpeedPreferences()
        testFocusTimerModel()
        testSystemMetricsReaderBounds()

        print("DynamicIslandTests: \(totalAssertions - failedAssertions)/\(totalAssertions) assertions passed.")
        if failedAssertions > 0 {
            exit(1)
        }
    }

    static func testCollapsedMetricRotation() {
        let rotation = CollapsedMetricRotation(startedAt: 100)
        let metrics: [CollapsedMetricItem] = [.cpu, .memory, .clock]
        check(rotation.current(in: [], uptime: 104) == nil, "No enabled metrics should leave the metric slot empty")
        check(rotation.current(in: [.clock], uptime: 159) == .clock, "A single selected metric should stay visible")
        check(rotation.current(in: metrics, uptime: 102.99) == .cpu, "First metric should remain until three seconds")
        check(rotation.current(in: metrics, uptime: 103) == .memory, "Second metric should appear after three seconds")
        check(rotation.current(in: metrics, uptime: 106) == .clock, "Third metric should appear after six seconds")
        check(rotation.current(in: metrics, uptime: 109) == .cpu, "The carousel should wrap to the first metric")
        check(rotation.current(in: metrics, uptime: 121) == .memory, "A delayed update should catch up without changing cadence")
    }

    static func testWebBookmarks() {
        let home = WebBookmark(title: "  ", address: " example.com/docs ")
        check(home?.title == "example.com" && home?.url.absoluteString == "https://example.com/docs",
              "A bare address should use HTTPS and take its title from the hostname")
        check(WebBookmark(title: "local", address: "localhost:8080")?.url.port == 8080,
              "A bare host and port should still be accepted")
        check(WebBookmark(title: "redirect", address: "example.com/?to=https://example.org") != nil,
              "An embedded URL should not be mistaken for the bookmark's scheme")
        check(WebBookmark(title: "", address: "file:///tmp/example") == nil
              && WebBookmark(title: "", address: "javascript:alert(1)") == nil
              && WebBookmark(title: "", address: "https://user:secret@example.com") == nil
              && WebBookmark(title: "", address: "https://") == nil,
              "Only valid web addresses without embedded credentials should be saved")

        let suite = "MakeTools.WebBookmarkTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = WebBookmarkStore(defaults: defaults)
        guard let home,
              let second = WebBookmark(title: "Other", address: "http://example.org"),
              let updated = WebBookmark(title: "Docs", address: home.url.absoluteString) else {
            check(false, "Could not prepare bookmark fixture")
            return
        }
        do {
            let empty = try store.load()
            _ = try store.add(home)
            _ = try store.add(second)
            let bookmarks = try store.add(updated)
            let reloaded = try WebBookmarkStore(defaults: defaults).load()
            check(empty.isEmpty, "A new profile should have no bookmarks")
            check(bookmarks == [updated, second] && reloaded == bookmarks,
                  "Bookmarks should persist, newest first, without duplicating the same URL")
            let remaining = try store.remove(url: updated.url)
            let persisted = try store.load()
            check(remaining == [second] && persisted == remaining, "Deleting one bookmark should persist and retain other entries")
            let unchanged = try store.remove(url: updated.url)
            check(unchanged == remaining, "Deleting an already removed bookmark should be safe")
            let removedLast = try store.remove(url: second.url)
            let persistedEmpty = try store.load()
            check(removedLast.isEmpty && persistedEmpty.isEmpty, "Deleting the last bookmark should persist an empty list")
        } catch {
            check(false, "Bookmark persistence failed: \(error)")
        }
    }

    static func testNetworkSpeedPreferences() {
        check(CollapsedMetricItem.restoredSelection(from: ["clock", "networkSpeed"]) == [.clock, .downloadSpeed, .uploadSpeed],
              "A previously enabled network metric should become two selected directions")
        check(CollapsedMetricItem.restoredSelection(from: ["downloadSpeed"]) == [.downloadSpeed],
              "A new single-direction selection should remain independent")
        check(CollapsedMetricItem.restoredSelection(from: []) == [], "An empty selection should remain empty")

        let suite = "MakeTools.NetworkPreferenceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefix = "feature."
        defaults.set(false, forKey: prefix + "networkSpeed")
        check(!DynamicIslandFeature.downloadSpeed.initialEnabled(in: defaults, keyPrefix: prefix),
              "A disabled legacy network switch should keep downloads hidden")
        check(!DynamicIslandFeature.uploadSpeed.initialEnabled(in: defaults, keyPrefix: prefix),
              "A disabled legacy network switch should keep uploads hidden")
        defaults.set(true, forKey: prefix + "downloadSpeed")
        check(DynamicIslandFeature.downloadSpeed.initialEnabled(in: defaults, keyPrefix: prefix)
              && !DynamicIslandFeature.uploadSpeed.initialEnabled(in: defaults, keyPrefix: prefix),
              "A newly changed download switch should not re-enable uploads")
    }

    static func testFileDragGesture() {
        var gesture = IslandFileDragGesture()
        check(!gesture.detectsFileDrag(pasteboardChangeCount: 4, leftButtonPressed: true, hasFileURLs: true),
              "An unobserved press cannot start file drag expansion")

        gesture.mouseDown(pasteboardChangeCount: 4)
        check(!gesture.detectsFileDrag(pasteboardChangeCount: 4, leftButtonPressed: true, hasFileURLs: true),
              "A window drag cannot reuse the previous gesture's file URLs")
        check(!gesture.detectsFileDrag(pasteboardChangeCount: 5, leftButtonPressed: true, hasFileURLs: false),
              "A new non-file drag does not trigger expansion")
        check(gesture.detectsFileDrag(pasteboardChangeCount: 6, leftButtonPressed: true, hasFileURLs: true),
              "New file URLs during a press can trigger expansion")
        check(!gesture.detectsFileDrag(pasteboardChangeCount: 6, leftButtonPressed: true, hasFileURLs: true),
              "The same pasteboard revision only triggers once")
        check(!gesture.detectsFileDrag(pasteboardChangeCount: 7, leftButtonPressed: false, hasFileURLs: true),
              "A delayed drag event cannot trigger expansion after release")

        gesture.mouseUp()
        check(!gesture.detectsFileDrag(pasteboardChangeCount: 7, leftButtonPressed: true, hasFileURLs: true),
              "Mouse-up discards the completed gesture")
        gesture.mouseDown(pasteboardChangeCount: 7)
        check(gesture.detectsFileDrag(pasteboardChangeCount: 8, leftButtonPressed: true, hasFileURLs: true),
              "A separate file drag can trigger expansion")
    }

    static func testSpeedFormattingAndFeatures() {
        check(SystemSnapshot.formatSpeed(0) == "0 B/s", "0 speed should format as 0 B/s")
        check(SystemSnapshot.formatSpeed(512) == "512 B/s", "Sub-KB speed should format as B/s")
        check(SystemSnapshot.formatSpeed(15 * 1024) == "15 KB/s", "KB speed should format cleanly")
        check(SystemSnapshot.formatSpeed(2.5 * 1024 * 1024) == "2.5 MB/s", "MB speed should format with 1 decimal")

        check(DynamicIslandFeature.allCases.contains(.calendarCountdown), "Should expose the calendar module")
        for feature in DynamicIslandFeature.allCases {
            check(!feature.title.isEmpty, "\(feature.rawValue) title should not be empty")
            check(!feature.subtitle.isEmpty, "\(feature.rawValue) subtitle should not be empty")
            check(!feature.symbolName.isEmpty, "\(feature.rawValue) symbolName should not be empty")
            check(feature.defaultEnabled, "\(feature.rawValue) should default to enabled")
        }
    }

    static func testCollapsedCustomizationAndShelfPreview() {
        check(CollapsedMetricItem.allCases.count == 7, "Should expose each network direction separately")
        check(SystemSnapshot.formatCompactSpeed(0) == "0B", "0 compact speed")
        check(SystemSnapshot.formatCompactSpeed(15 * 1024) == "15K", "KB compact speed")
        check(SystemSnapshot.formatCompactSpeed(2.4 * 1024 * 1024) == "2.4M", "MB compact speed")

        let snap = SystemSnapshot(
            cpuUsage: 0.23,
            memoryUsedBytes: 8 * 1_073_741_824,
            memoryTotalBytes: 16 * 1_073_741_824,
            memoryUsage: 0.50,
            batteryPercent: 84,
            isCharging: true,
            downloadBytesPerSec: 12 * 1024,
            uploadBytesPerSec: 2 * 1024,
            volume: 0.45,
            isMuted: false
        )
        check(snap.formatCollapsedMetric(.cpu) == "CPU 23%", "CPU collapsed format")
        check(snap.formatCollapsedMetric(.memory) == "内存 50%", "Memory collapsed format")
        check(snap.formatCollapsedMetric(.downloadSpeed) == "↓12K", "Download collapsed format")
        check(snap.formatCollapsedMetric(.uploadSpeed) == "↑2K", "Upload collapsed format")
        check(snap.formatCollapsedMetric(.battery) == "⚡84%", "Charging battery collapsed format")
        check(snap.formatCollapsedMetric(.volume) == "音量 45%", "Volume collapsed format")

        let screen = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let narrow = IslandGeometry.compute(screenFrame: screen, safeAreaTop: 0, notchWidth: nil, style: .auto, state: .collapsed, collapsedDesiredWidth: 90)
        check(narrow.pillSize.width == 136, "Collapsed pill should clamp to min 136pt")
        let wide = IslandGeometry.compute(screenFrame: screen, safeAreaTop: 0, notchWidth: nil, style: .auto, state: .collapsed, collapsedDesiredWidth: 310)
        check(wide.pillSize.width == 310, "Collapsed pill should expand to requested multi-metric width")
        let capped = IslandGeometry.compute(screenFrame: screen, safeAreaTop: 0, notchWidth: nil, style: .auto, state: .collapsed, collapsedDesiredWidth: 900)
        check(capped.pillSize.width == 680, "Collapsed pill should clamp to max 680pt")

        check(ShelfPreviewHelper.classify(url: URL(fileURLWithPath: "/tmp/photo.png")) == .image, "PNG should classify as image")
        check(ShelfPreviewHelper.classify(url: URL(fileURLWithPath: "/tmp/shot.jpg")) == .image, "JPG should classify as image")
        check(ShelfPreviewHelper.classify(url: URL(fileURLWithPath: "/tmp/README.md")) == .text, "Markdown should classify as text")
        check(ShelfPreviewHelper.classify(url: URL(fileURLWithPath: "/tmp/Makefile")) == .text, "Makefile should classify as text")
        check(ShelfPreviewHelper.classify(url: URL(fileURLWithPath: "/tmp/archive.zip")) == .other, "ZIP should classify as other")

        let fixture = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("md")
        defer { try? FileManager.default.removeItem(at: fixture) }
        let expected = "# File shelf test"
        do {
            try expected.write(to: fixture, atomically: true, encoding: .utf8)
            check(ShelfPreviewHelper.readTextSnippet(from: fixture) == expected,
                  "Should read Markdown text from the shelf fixture")
        } catch {
            check(false, "Could not create shelf fixture: \(error)")
        }
    }

    static func testFocusTimerModel() {
        let delayed = FocusTimerModel(minutes: 1)
        delayed.start()
        check(!delayed.tick(elapsedSeconds: 17) && delayed.remainingSeconds == 43,
              "A delayed timer callback should consume the elapsed time")
        check(delayed.tick(elapsedSeconds: 50) && delayed.remainingSeconds == 0 && !delayed.isRunning,
              "A timer overdue after sleep should complete without going below zero")
        check(!delayed.tick(elapsedSeconds: 20), "Completion should not repeat after a delayed callback")

        let timer = FocusTimerModel(minutes: 1)
        check(timer.totalSeconds == 60, "1 minute duration should equal 60 seconds")
        check(timer.formattedRemaining == "01:00", "Initial formatted time should be 01:00")
        check(!timer.isRunning, "Timer should start paused")

        timer.start()
        check(timer.isRunning, "Timer should be running after start()")

        let completedEarly = timer.tick()
        check(!completedEarly, "Ticking from 60 to 59 should not complete")
        check(timer.remainingSeconds == 59, "Remaining seconds should decrement to 59")
        check(timer.formattedRemaining == "00:59", "Formatted time should be 00:59")

        timer.pause()
        let pausedTick = timer.tick()
        check(!pausedTick && timer.remainingSeconds == 59, "Ticking while paused should not change remaining time")

        timer.setDuration(minutes: 1)
        timer.start()
        var completedCount = 0
        for _ in 0..<60 {
            if timer.tick() {
                completedCount += 1
            }
        }
        check(completedCount == 1, "Timer should complete exactly once at 0")
        check(timer.remainingSeconds == 0 && !timer.isRunning, "Completed timer should stop at 0")

        timer.reset()
        check(timer.remainingSeconds == 60 && !timer.isRunning, "Reset should restore totalSeconds and pause")
    }

    static func testSystemMetricsReaderBounds() {
        let reader = SystemMetricsReader()
        let snap = reader.sample()
        check((0.0...1.0).contains(snap.cpuUsage), "CPU usage should be within 0...1")
        check((0.0...1.0).contains(snap.memoryUsage), "Memory usage should be within 0...1")
        check(snap.memoryTotalBytes > 0, "Total memory should be positive")
        if let battery = snap.batteryPercent {
            check((0...100).contains(battery), "Battery percent should be within 0...100")
        }
        check(snap.downloadBytesPerSec >= 0, "Download speed should be non-negative")
        check(snap.uploadBytesPerSec >= 0, "Upload speed should be non-negative")
        if let vol = snap.volume {
            check((0.0...1.0).contains(vol), "Volume should be within 0...1")
        }
    }
}
