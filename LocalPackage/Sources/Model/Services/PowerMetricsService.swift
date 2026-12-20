/*
 PowerMetricsService.swift
 RunCat Neo (Power Edition)

 自定义新增：每秒读取一次 AppleSmartBattery 的 PowerTelemetryData，
 把充放电功率推给全局状态（驱动小猫动画速度 + 仪表盘曲线），
 并且每 3 分钟把当前功率追加为一个历史采样点（持久化到 Application Support）。
 */

import DataSource
import Foundation
import IOKit

final class PowerMetricsService: @unchecked Sendable {
    /// 历史采样间隔：3 分钟
    private static let sampleInterval: TimeInterval = 180
    /// 历史最多保留的点数（约 40 天）
    private static let maxSamples = 20000

    private let appStateClient: AppStateClient
    private var samples: [PowerSample] = []
    private var didLoadHistory = false

    init(_ appDependencies: AppDependencies) {
        self.appStateClient = appDependencies.appStateClient
    }

    func run() async {
        while !Task.isCancelled {
            poll()
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func poll() {
        if !didLoadHistory {
            samples = Self.loadHistory()
            didLoadHistory = true
        }
        guard let raw = Self.readBatteryInfo() else { return }

        let now = Date()
        let lastTimestamp = samples.last?.timestamp
        if lastTimestamp == nil || now.timeIntervalSince(lastTimestamp!) >= Self.sampleInterval {
            let sample = PowerSample(
                timestamp: now,
                isCharging: raw.isCharging,
                watts: raw.isCharging ? raw.chargeWatts : raw.drainWatts,
                level: raw.level
            )
            samples.append(sample)
            if samples.count > Self.maxSamples {
                samples.removeFirst(samples.count - Self.maxSamples)
            }
            Self.saveHistory(samples)
        }

        let info = PowerInfo(
            isCharging: raw.isCharging,
            isPluggedIn: raw.isPluggedIn,
            chargeWatts: raw.chargeWatts,
            drainWatts: raw.drainWatts,
            batteryWatts: raw.batteryWatts,
            level: raw.level,
            voltage: raw.voltage,
            current: raw.current,
            samples: samples
        )
        appStateClient.send(\.powerInfo, info)
    }

    // MARK: - IOKit 读取 AppleSmartBattery

    private struct RawPower {
        var isCharging: Bool
        var isPluggedIn: Bool
        var chargeWatts: Double
        var drainWatts: Double
        var batteryWatts: Double
        var level: Int?
        var voltage: Double?
        var current: Double?
    }

    private static func readBatteryInfo() -> RawPower? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }
        var properties: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = properties?.takeRetainedValue() as? [String: Any] else {
            return nil
        }
        let telemetry = dict["PowerTelemetryData"] as? [String: Any] ?? [:]
        let charger = dict["ChargerData"] as? [String: Any] ?? [:]

        let isPluggedIn = bool(dict["ExternalConnected"])
        let isCharging = bool(dict["IsCharging"]) || bool(charger["IsCharging"])
        let rawSystemPowerIn = double(telemetry["SystemPowerIn"]) ?? 0
        let rawBatteryPower = signedDouble(telemetry["BatteryPower"]) ?? 0
        let rawSystemLoad = double(telemetry["SystemLoad"]) ?? 0
        // 睡眠唤醒后的头一两秒，PowerTelemetryData 可能整块为 0（同时电池电流也是 0）。
        // 这时丢弃本次读数，保留上一次有效值，避免界面闪成 0W 并污染历史采样点。
        if rawSystemPowerIn == 0, rawBatteryPower == 0, rawSystemLoad == 0 {
            if isCharging || !isPluggedIn { return nil }
        }
        let systemPowerIn = rawSystemPowerIn / 1000.0
        let batteryPower = rawBatteryPower / 1000.0
        let systemLoad = rawSystemLoad / 1000.0

        let chargeWatts = isCharging ? max(0, systemPowerIn) : 0
        let batteryWatts = isCharging ? max(0, batteryPower) : 0
        let drainWatts: Double
        if batteryPower < 0 {
            drainWatts = -batteryPower
        } else if !isPluggedIn, systemLoad > 0 {
            drainWatts = systemLoad
        } else {
            drainWatts = 0
        }
        let voltage = (double(dict["AppleRawBatteryVoltage"]) ?? 0) / 1000.0
        let current = (signedDouble(dict["InstantAmperage"]) ?? 0) / 1000.0
        return RawPower(
            isCharging: isCharging,
            isPluggedIn: isPluggedIn,
            chargeWatts: roundToTenths(chargeWatts),
            drainWatts: roundToTenths(drainWatts),
            batteryWatts: roundToTenths(batteryWatts),
            level: int(dict["CurrentCapacity"]),
            voltage: voltage > 0 ? voltage : nil,
            current: current != 0 ? current : nil
        )
    }

    private static func roundToTenths(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }

    private static func number(_ value: Any?) -> NSNumber? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
            return nil
        }
        return number
    }

    private static func double(_ value: Any?) -> Double? {
        number(value)?.doubleValue
    }

    private static func int(_ value: Any?) -> Int? {
        number(value)?.intValue
    }

    private static func bool(_ value: Any?) -> Bool {
        (value as? NSNumber)?.boolValue ?? false
    }

    /// ioreg 可能把负数按无符号位模式给出（如 BatteryPower 放电时为 0xff...），这里还原成有符号数
    private static func signedDouble(_ value: Any?) -> Double? {
        guard let number = number(value) else { return nil }
        let unsigned = number.uint64Value
        if unsigned >= (UInt64(1) << 63) {
            return Double(Int64(bitPattern: unsigned))
        }
        return number.doubleValue
    }

    // MARK: - 历史采样持久化

    private static var historyDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("RunCatNeoPower", isDirectory: true)
    }

    private static var historyFileURL: URL {
        historyDirectoryURL.appendingPathComponent("power-history.json")
    }

    private static func loadHistory() -> [PowerSample] {
        guard let data = try? Data(contentsOf: historyFileURL),
              let decoded = try? JSONDecoder().decode([PowerSample].self, from: data) else {
            return []
        }
        return Array(decoded.suffix(maxSamples))
    }

    private static func saveHistory(_ samples: [PowerSample]) {
        do {
            try FileManager.default.createDirectory(at: historyDirectoryURL, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(samples)
            try data.write(to: historyFileURL, options: .atomic)
        } catch {
            // 历史写盘失败不影响实时显示
        }
    }
}
