/*
 PowerCardView.swift
 RunCat Neo (Power Edition)

 自定义新增：点开菜单栏小猫后的详情卡片 —— 当前充/放电功率 + 最近 3 小时充放电功率曲线
（每 3 分钟一个采样点，充电为绿色、放电为橙色）。
 */

import DataSource
import SwiftUI

struct PowerCardView: View {
    var powerInfo: PowerInfo?

    private var statusTitle: String {
        guard let powerInfo else { return "Power" }
        if powerInfo.isCharging { return "Charging" }
        return powerInfo.isPluggedIn ? "Plugged In" : "On Battery"
    }

    private var statusIcon: String {
        powerInfo?.isCharging == true ? "bolt.fill" : "bolt.slash.fill"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: statusIcon)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: statusTitle)
                if let powerInfo {
                    currentValues(powerInfo)
                    PowerCurveView(samples: powerInfo.samples)
                    legend
                } else {
                    Text("Reading power…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .fixedSize()
        .padding(.leading, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(.fill.quaternary, in: .rect(cornerRadius: 12))
    }

    private func currentValues(_ info: PowerInfo) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: "Charge: \(String(format: "%.1f", info.chargeWatts)) W")
                .foregroundStyle(info.isCharging ? Color.green : Color.secondary)
            Text(verbatim: "Drain: \(String(format: "%.1f", info.drainWatts)) W")
                .foregroundStyle(!info.isCharging && info.drainWatts > 0 ? Color.orange : Color.secondary)
        }
        .font(.caption)
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendItem(color: .orange, text: "Drain (left)")
            legendItem(color: .green, text: "Charge (right)")
            Spacer(minLength: 0)
            Text("3h · every 3 min")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
        }
        .frame(width: 300, alignment: .leading)
    }

    private func legendItem(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
        }
    }
}

/// 充放电双曲线（单图双纵轴）：
/// 左纵轴（橙色）只给放电 Drain，按数据最低/最高自适应刻度，几瓦的小波动也能占满图高；
/// 右纵轴（绿色）只给充电 Charge，从 0 到峰值取整，65W 快充也不会把放电曲线压扁。
struct PowerCurveView: View {
    var samples: [PowerSample]

    private struct Axis {
        let min: Double
        let max: Double
        var mid: Double { (min + max) / 2 }
        var span: Double { Swift.max(0.5, max - min) }
    }

    /// 左轴：放电，按有放电量的点自适应
    private var drainAxis: Axis {
        let values = samples.filter { !$0.isCharging && $0.watts > 0 }.map(\.watts)
        guard let low = values.min(), let high = values.max() else {
            return Axis(min: 0, max: 10)
        }
        let dataSpan = Swift.max(high - low, 0.5)
        let padding = Swift.max(0.3, dataSpan * 0.08)
        let lower = Swift.max(0, ((low - padding) * 2).rounded(.down) / 2)
        var upper = ((high + padding) * 2).rounded(.up) / 2
        if upper - lower < 2 {
            upper = lower + 2
        }
        return Axis(min: lower, max: upper)
    }

    /// 右轴：充电，0 到峰值向上取整到 5W
    private var chargeAxis: Axis {
        let values = samples.filter { $0.isCharging && $0.watts > 0 }.map(\.watts)
        guard let peak = values.max() else {
            return Axis(min: 0, max: 70)
        }
        let upper = Swift.max(10, (peak / 5).rounded(.up) * 5)
        return Axis(min: 0, max: upper)
    }

    private var hasChargeData: Bool {
        samples.contains { $0.isCharging }
    }

    var body: some View {
        Canvas { context, size in
            draw(&context, size: size)
        }
        .frame(width: 300, height: 84)
    }

    private func wattsLabel(_ value: Double) -> String {
        if abs(value - value.rounded()) < 0.05 {
            return "\(Int(value.rounded()))W"
        }
        return String(format: "%.1fW", value)
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize) {
        let left: CGFloat = 30
        let right: CGFloat = 30
        let top: CGFloat = 4
        let bottom: CGFloat = 14
        let plotWidth = size.width - left - right
        let plotHeight = size.height - top - bottom
        let bottomY = top + plotHeight
        let leftAxis = drainAxis
        let rightAxis = chargeAxis

        // 左轴（放电，橙色）：网格线 + 刻度
        for value in [leftAxis.min, leftAxis.mid, leftAxis.max] {
            let ratio = (value - leftAxis.min) / leftAxis.span
            let lineY = top + plotHeight * CGFloat(1 - ratio)
            var line = Path()
            line.move(to: CGPoint(x: left, y: lineY))
            line.addLine(to: CGPoint(x: size.width - right, y: lineY))
            context.stroke(line, with: .color(.secondary.opacity(0.18)), lineWidth: 0.5)
            let label = Text(verbatim: wattsLabel(value))
                .font(.system(size: 7))
                .foregroundStyle(Color.orange.opacity(0.9))
            context.draw(label, at: CGPoint(x: left - 3, y: lineY), anchor: .trailing)
        }

        // 右轴（充电，绿色）：只在有充电数据时显示刻度和短刻度线
        if hasChargeData {
            for value in [rightAxis.min, rightAxis.mid, rightAxis.max] {
                let ratio = (value - rightAxis.min) / rightAxis.span
                let lineY = top + plotHeight * CGFloat(1 - ratio)
                var tick = Path()
                tick.move(to: CGPoint(x: size.width - right, y: lineY))
                tick.addLine(to: CGPoint(x: size.width - right + 2, y: lineY))
                context.stroke(tick, with: .color(.green.opacity(0.6)), lineWidth: 0.5)
                let label = Text(verbatim: wattsLabel(value))
                    .font(.system(size: 7))
                    .foregroundStyle(Color.green.opacity(0.9))
                context.draw(label, at: CGPoint(x: size.width - right + 4, y: lineY), anchor: .leading)
            }
        }

        guard let first = samples.first, let last = samples.last else {
            let empty = Text("No samples yet")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            context.draw(empty, at: CGPoint(x: left + plotWidth / 2, y: size.height / 2))
            return
        }

        let startTime = first.timestamp.timeIntervalSinceReferenceDate
        let endTime = Swift.max(last.timestamp.timeIntervalSinceReferenceDate, startTime + 1)
        let timeSpan = endTime - startTime

        func x(_ timestamp: Date) -> CGFloat {
            let t = timestamp.timeIntervalSinceReferenceDate
            let ratio = timeSpan > 0 ? (t - startTime) / timeSpan : 0
            return left + plotWidth * CGFloat(ratio)
        }

        func y(_ watts: Double, charging: Bool) -> CGFloat {
            let bounds = charging ? rightAxis : leftAxis
            let ratio = Swift.max(0, Swift.min(1, (watts - bounds.min) / bounds.span))
            return top + plotHeight * CGFloat(1 - ratio)
        }

        // 按状态切分为连续的「充电段」与「放电段」，避免跨状态连线
        var runs: [(isCharging: Bool, points: [PowerSample])] = []
        for sample in samples {
            if let lastRun = runs.last, lastRun.isCharging == sample.isCharging {
                runs[runs.count - 1].points.append(sample)
            } else {
                runs.append((sample.isCharging, [sample]))
            }
        }

        for run in runs {
            let color: Color = run.isCharging ? .green : .orange
            let points = run.points.map { CGPoint(x: x($0.timestamp), y: y($0.watts, charging: run.isCharging)) }
            if points.count >= 2 {
                var area = Path()
                area.move(to: CGPoint(x: points[0].x, y: bottomY))
                for point in points { area.addLine(to: point) }
                area.addLine(to: CGPoint(x: points[points.count - 1].x, y: bottomY))
                area.closeSubpath()
                context.fill(area, with: .color(color.opacity(0.15)))

                var line = Path()
                line.move(to: points[0])
                for point in points.dropFirst() { line.addLine(to: point) }
                context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            for point in points {
                let dot = Path(ellipseIn: CGRect(x: point.x - 1.5, y: point.y - 1.5, width: 3, height: 3))
                context.fill(dot, with: .color(color))
            }
        }

        // X 轴起止时间
        let startLabel = Text(verbatim: clockText(first.timestamp)).font(.system(size: 7)).foregroundStyle(.secondary)
        let endLabel = Text(verbatim: clockText(last.timestamp)).font(.system(size: 7)).foregroundStyle(.secondary)
        context.draw(startLabel, at: CGPoint(x: left, y: size.height - 6), anchor: .leading)
        context.draw(endLabel, at: CGPoint(x: size.width - right, y: size.height - 6), anchor: .trailing)
    }

    private func clockText(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", components.hour ?? 0, components.minute ?? 0)
    }
}
