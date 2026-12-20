/*
 PowerInfo.swift
 RunCat Neo (Power Edition)

 自定义新增：充放电功率实时信息 + 每 3 分钟一个点的历史采样。
 */

import Foundation

public struct PowerSample: Sendable, Codable, Equatable {
    public var timestamp: Date
    public var isCharging: Bool
    /// 充电时为适配器输入功率（W），未充电时为电池放电功率（W）
    public var watts: Double
    public var level: Int?

    public init(timestamp: Date, isCharging: Bool, watts: Double, level: Int? = nil) {
        self.timestamp = timestamp
        self.isCharging = isCharging
        self.watts = watts
        self.level = level
    }
}

public struct PowerInfo: Sendable, Equatable {
    public var isCharging: Bool
    public var isPluggedIn: Bool
    /// 适配器输入到整机的功率（W），未充电时为 0
    public var chargeWatts: Double
    /// 电池放电功率（W），充电时为 0
    public var drainWatts: Double
    /// 实际充入电池的功率（W）
    public var batteryWatts: Double
    public var level: Int?
    /// 电池端电压（V）
    public var voltage: Double?
    /// 电池端电流（A）
    public var current: Double?
    /// 历史采样点（旧 → 新），每 3 分钟一个点
    public var samples: [PowerSample]

    /// 当前正在发生的功率：充电时是充电功率，否则是放电功率
    public var activeWatts: Double {
        isCharging ? chargeWatts : drainWatts
    }

    public init(
        isCharging: Bool,
        isPluggedIn: Bool,
        chargeWatts: Double,
        drainWatts: Double,
        batteryWatts: Double,
        level: Int?,
        voltage: Double?,
        current: Double?,
        samples: [PowerSample]
    ) {
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.chargeWatts = chargeWatts
        self.drainWatts = drainWatts
        self.batteryWatts = batteryWatts
        self.level = level
        self.voltage = voltage
        self.current = current
        self.samples = samples
    }
}
