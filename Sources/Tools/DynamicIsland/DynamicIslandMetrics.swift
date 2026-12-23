import AppKit
import AudioToolbox
import CoreAudio
import Darwin
import Foundation
import IOKit.ps
import IOKit.pwr_mgt
import UniformTypeIdentifiers

/// Individual toggleable feature modules inside the Dynamic Island.

public final class SystemAudioController {
    public init() {}

    public func getDefaultOutputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var dataSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &deviceID
        )
        guard status == noErr, deviceID != AudioDeviceID(kAudioObjectUnknown) else {
            return nil
        }
        return deviceID
    }

    public func getVolume() -> Float? {
        guard let deviceID = getDefaultOutputDeviceID() else { return nil }

        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddr) {
            var volume: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(deviceID, &virtualAddr, 0, nil, &size, &volume) == noErr {
                return min(1.0, max(0.0, volume))
            }
        }

        var scalarAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 1
        )
        if AudioObjectHasProperty(deviceID, &scalarAddr) {
            var volume: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(deviceID, &scalarAddr, 0, nil, &size, &volume) == noErr {
                return min(1.0, max(0.0, volume))
            }
        }
        return nil
    }

    @discardableResult
    public func setVolume(_ value: Float) -> Bool {
        guard let deviceID = getDefaultOutputDeviceID() else { return false }
        var clamped: Float32 = min(1.0, max(0.0, value))
        let size = UInt32(MemoryLayout<Float32>.size)

        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddr),
           AudioObjectSetPropertyData(deviceID, &virtualAddr, 0, nil, size, &clamped) == noErr {
            return true
        }

        var scalarAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: 1
        )
        if AudioObjectHasProperty(deviceID, &scalarAddr),
           AudioObjectSetPropertyData(deviceID, &scalarAddr, 0, nil, size, &clamped) == noErr {
            return true
        }
        return false
    }

    public func getMuted() -> Bool? {
        guard let deviceID = getDefaultOutputDeviceID() else { return nil }
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &muteAddr) else { return nil }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &size, &muted) == noErr else {
            return nil
        }
        return muted != 0
    }

    @discardableResult
    public func setMuted(_ isMuted: Bool) -> Bool {
        guard let deviceID = getDefaultOutputDeviceID() else { return false }
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &muteAddr) else { return false }
        var muted: UInt32 = isMuted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectSetPropertyData(deviceID, &muteAddr, 0, nil, size, &muted) == noErr
    }
}

/// Manages an IOKit display-sleep prevention assertion (Caffeine / Keep-Awake).
public final class KeepAwakeController {
    public private(set) var isActive: Bool = false
    private var assertionID: IOPMAssertionID = 0

    public init() {}

    deinit {
        _ = setActive(false)
    }

    @discardableResult
    public func setActive(_ active: Bool) -> Bool {
        if active == isActive {
            return true
        }
        if active {
            var newID: IOPMAssertionID = 0
            let status = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "MakeTools DynamicIsland KeepAwake" as CFString,
                &newID
            )
            if status == kIOReturnSuccess {
                assertionID = newID
                isActive = true
                return true
            }
            return false
        } else {
            if assertionID != 0 {
                IOPMAssertionRelease(assertionID)
                assertionID = 0
            }
            isActive = false
            return true
        }
    }
}

/// Reads delta CPU utilization, memory usage, battery state, network throughput, and audio status.
public final class SystemMetricsReader {
    private var previousTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    private var previousNetSample: (inBytes: UInt64, outBytes: UInt64, timestamp: Date)?
    private let audioController = SystemAudioController()

    public init() {}

    public func sample() -> SystemSnapshot {
        let cpu = sampleCPU()
        let (usedBytes, totalBytes, memRatio) = sampleMemory()
        let (batteryPercent, isCharging) = sampleBattery()
        let (downSpeed, upSpeed) = sampleNetworkSpeed()
        let volume = audioController.getVolume()
        let isMuted = audioController.getMuted() ?? false

        return SystemSnapshot(
            cpuUsage: cpu,
            memoryUsedBytes: usedBytes,
            memoryTotalBytes: totalBytes,
            memoryUsage: memRatio,
            batteryPercent: batteryPercent,
            isCharging: isCharging,
            downloadBytesPerSec: downSpeed,
            uploadBytesPerSec: upSpeed,
            volume: volume,
            isMuted: isMuted
        )
    }

    private func sampleCPU() -> Double {
        var cpuInfo = host_cpu_load_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let result = withUnsafeMutablePointer(to: &cpuInfo) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return 0
        }

        let user = UInt64(cpuInfo.cpu_ticks.0)
        let system = UInt64(cpuInfo.cpu_ticks.1)
        let idle = UInt64(cpuInfo.cpu_ticks.2)
        let nice = UInt64(cpuInfo.cpu_ticks.3)

        defer {
            previousTicks = (user, system, idle, nice)
        }

        guard let prev = previousTicks else {
            let total = user + system + idle + nice
            guard total > 0 else { return 0 }
            return Double(user + system + nice) / Double(total)
        }

        let dUser = user >= prev.user ? user - prev.user : 0
        let dSystem = system >= prev.system ? system - prev.system : 0
        let dIdle = idle >= prev.idle ? idle - prev.idle : 0
        let dNice = nice >= prev.nice ? nice - prev.nice : 0

        let totalDelta = dUser + dSystem + dIdle + dNice
        guard totalDelta > 0 else { return 0 }
        let busyDelta = dUser + dSystem + dNice
        return min(1.0, max(0.0, Double(busyDelta) / Double(totalDelta)))
    }

    private func sampleMemory() -> (used: UInt64, total: UInt64, ratio: Double) {
        let total = ProcessInfo.processInfo.physicalMemory
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let result = withUnsafeMutablePointer(to: &vmStats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, total > 0 else {
            return (0, total, 0)
        }

        let pageSize = UInt64(vm_kernel_page_size)
        let active = UInt64(vmStats.active_count)
        let wired = UInt64(vmStats.wire_count)
        let compressed = UInt64(vmStats.compressor_page_count)
        let used = (active + wired + compressed) * pageSize
        let clampedUsed = min(used, total)
        let ratio = min(1.0, max(0.0, Double(clampedUsed) / Double(total)))
        return (clampedUsed, total, ratio)
    }

    private func sampleBattery() -> (percent: Int?, isCharging: Bool) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return (nil, false)
        }

        for source in list {
            guard let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            guard let current = info[kIOPSCurrentCapacityKey as String] as? Int,
                  let maxCap = info[kIOPSMaxCapacityKey as String] as? Int,
                  maxCap > 0 else {
                continue
            }
            let percent = min(100, max(0, Int((Double(current) / Double(maxCap) * 100.0).rounded())))
            let charging = (info[kIOPSIsChargingKey as String] as? Bool) ?? false
            return (percent, charging)
        }

        return (nil, false)
    }

    private func sampleNetworkSpeed() -> (download: Double, upload: Double) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else {
            return (0, 0)
        }
        defer { freeifaddrs(first) }

        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            if isUp && !isLoopback,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let data = current.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                totalIn &+= UInt64(data.pointee.ifi_ibytes)
                totalOut &+= UInt64(data.pointee.ifi_obytes)
            }
            ptr = current.pointee.ifa_next
        }

        let now = Date()
        defer {
            previousNetSample = (totalIn, totalOut, now)
        }

        guard let prev = previousNetSample else {
            return (0, 0)
        }
        let dt = now.timeIntervalSince(prev.timestamp)
        guard dt > 0.05 else {
            return (0, 0)
        }
        let dIn = totalIn >= prev.inBytes ? Double(totalIn - prev.inBytes) : 0
        let dOut = totalOut >= prev.outBytes ? Double(totalOut - prev.outBytes) : 0
        return (dIn / dt, dOut / dt)
    }
}

/// Countdown timer model driving the Focus Live Activity in the Dynamic Island.
public final class FocusTimerModel {
    public private(set) var totalSeconds: Int
    public private(set) var remainingSeconds: Int
    public private(set) var isRunning: Bool = false

    public init(minutes: Int = 25) {
        let clamped = max(1, minutes)
        self.totalSeconds = clamped * 60
        self.remainingSeconds = clamped * 60
    }

    public func setDuration(minutes: Int) {
        let clamped = max(1, minutes)
        totalSeconds = clamped * 60
        remainingSeconds = totalSeconds
        isRunning = false
    }

    public func start() {
        if remainingSeconds <= 0 {
            remainingSeconds = totalSeconds
        }
        isRunning = true
    }

    public func pause() {
        isRunning = false
    }

    public func toggle() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    public func reset() {
        isRunning = false
        remainingSeconds = totalSeconds
    }

    /// Advances by elapsed whole seconds and reports completion once.
    @discardableResult
    public func tick(elapsedSeconds: Int = 1) -> Bool {
        guard isRunning, elapsedSeconds > 0 else { return false }
        remainingSeconds = max(0, remainingSeconds - min(remainingSeconds, elapsedSeconds))
        if remainingSeconds > 0 { return false }
        isRunning = false
        return true
    }

    public var formattedRemaining: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        let elapsed = totalSeconds - remainingSeconds
        return min(1.0, max(0.0, Double(elapsed) / Double(totalSeconds)))
    }
}
