# RunCat Neo · 功率监控版（Power Edition）

基于 RunCat Neo 1.3.0（Apache-2.0）的个人定制 fork：

- 新增 `PowerMetricsService`：每秒通过 IOKit 读取 `AppleSmartBattery` 的 `PowerTelemetryData`，
  得到充电功率、放电功率、电量；每 3 分钟把采样点写入
  `~/Library/Application Support/RunCatNeoPower/power-history.json`（最多 20000 点）。
  睡眠唤醒后遥测短暂全 0 的读数会被丢弃，不会污染曲线。
- 新增 `PowerCardView`：点开菜单栏摆锤图标后的详情卡片底部显示「单图双纵轴」充放电曲线：
  - 左轴（橙色）Drain 放电：按窗口内数据最低/最高自适应，小波动也清晰；
  - 右轴（绿色）Charge 充电：0 → 峰值向上取整到 5W（兼容 65W 快充）；
  - 并有 Charge / Drain 实时功率读数。
- 动画速度保持 RunCat 原版逻辑（CPU 使用率驱动）。
- `AppShell/`：不依赖完整 Xcode 的 SwiftPM 可执行入口（`RunCatNeoPowerApp`），
  用于在只有 Command Line Tools 的环境下编译后与原 App 的 Resources 重新组装成 `.app`。
- `LocalPackage/Sources/UserInterface/BundleModuleShim.swift`：CLT 环境无法运行 actool，
  复用已安装 App 内编译好的资源 bundle 所需的编译期符号垫片。
- 若干 SwiftUI 新宏（`@Entry`、`@ContentBuilder`）被替换为等价的传统写法以便在 macOS 26 SDK 下编译。

原始项目：https://github.com/runcat-dev/RunCatNeo
