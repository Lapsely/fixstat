<img src="App/AppIcon.svg" width="112" alt="FixStat 图标">

# FixStat

**免费开源的 macOS 菜单栏硬件监控与诊断工具，专为 Mac 芯片级维修打造。**

[English](README.md) · [Türkçe](README.tr.md)

> **系统要求：** Intel Mac 需 macOS 10.13 High Sierra 或更高版本，Apple 芯片 Mac 需 macOS 11 Big Sur
> 或更高版本。一个通用版应用同时支持两种架构：macOS 14 及以上使用 SwiftUI 界面，更早的系统使用功能相同的
> AppKit 界面。
>
> **下载：** [Releases](../../releases/latest) 页面中的 `FixStat.dmg`。请只从
> [github.com/Lapsely/fixstat](https://github.com/Lapsely/fixstat/releases) 下载，其他网站提供的副本均非官方发布。
>
> **语言：** 应用界面目前只有英文和土耳其文，中文系统上会显示英文。本页是概要，内容以[英文 README](README.md) 为准。

FixStat 在菜单栏显示电池、温度、风扇和系统数据。传感器名称按 Mac 机型整理，并标明是否经过负载测试验证；
技师模式还会显示平时要从 `ioreg` 里翻找的电量计原始数据。

| 默认面板 | 技师模式 |
|---|---|
| ![默认面板](docs/screenshots/en/panel-light.png) | ![技师模式](docs/screenshots/en/technician-dark.png) |

![实时监视器](docs/screenshots/en/live-monitor.png)
<sub>实时监视器：短时 CPU 负载下的整机功耗、性能核簇供电和 CPU 温度，负载从标记 M1 处开始。</sub>

![温度传感器检查](docs/screenshots/en/sensor-check.png)
<sub>温度传感器检查，图中的两处故障为模拟。</sub>

## 与 Stats、iStat Menus 有什么不同

- **按机型命名的传感器。** 不再只是 `Tp09`、`TG0B` 这样的原始键名。名称来自真机负载测试（单核、多核、GPU、
  SSD、充电器），测试确认过的标为“已验证”，其余标为“估计”。数据都在公开的
  [sensor-map.json](SensorMaps/sensor-map.json) 里。
- **电池细节。** 设计容量与实际最大容量、循环次数、各电芯电压及不均衡提醒、电池包生产日期、历史最低电压，
  以及电池和电源适配器的原装一致性检查。该检查只比对数据是否吻合，不能作为原装证明。
- **SSD 健康。** 读取 NVMe、AHCI / SATA 的 SMART，在支持的 macOS 版本上也能读取 USB 硬盘盒里的 SATA 硬盘；
  另有写入校验测试和只读全盘扫描。
- **供电与耗电。** Apple 芯片机型可查看各路供电的电压和电流；可测量睡眠和关机状态下的耗电，帮助区分是软件唤醒、
  电池自放电还是主板漏电。
- **硬件检测。** 键盘、触控板、屏幕、扬声器、麦克风、摄像头、触控栏、风扇、温度传感器、USB 端口和开合角度，
  完成后可导出 PDF 报告。
- **崩溃与关机记录。** 汇总内核崩溃（panic）和上次关机原因，并提示可能相关的部位。

## 安全与隐私

- **只读。** 从不写入 SMC，不提供风扇控制。日常监控不需要管理员权限；只有可选的 SSD 全盘扫描会要求输入密码并需要
  完全磁盘访问权限，而且对磁盘只读不写。
- **不收集数据。** 没有统计，也没有遥测。唯一的联网行为是每天向 GitHub 查询一次新版本，可在设置中关闭。
- **序列号默认打码。** 所有界面和导出的报告都是如此。

## 安装

1. 从 [Releases](../../releases/latest) 下载 `FixStat.dmg`，打开后把 FixStat 拖到“应用程序”文件夹。
2. FixStat 尚未经过 Apple 公证，首次打开会被 macOS 拦截一次：
   - macOS 15 及以上：先双击打开一次，再到 **系统设置 › 隐私与安全性** 点按 **仍要打开**。
   - macOS 14 及更早版本：在“应用程序”中右键点按 FixStat，选择 **打开**。
3. FixStat 运行在菜单栏中，需要时可在设置里开启登录时自动打开。

详细步骤见 [INSTALL.md](INSTALL.md)（英文）。

从源码构建（macOS 14 及以上，Xcode 16 或更高版本）：

```bash
git clone https://github.com/Lapsely/fixstat.git
cd fixstat
scripts/build-app.sh
open build/FixStat.app
```

## 参与贡献

最需要的是更多机型的传感器数据，方法见 [CONTRIBUTING.md](CONTRIBUTING.md)。发现问题欢迎提交
[issue](https://github.com/Lapsely/fixstat/issues)，中文、英文都可以，请附上机型标识（例如 `Mac14,2`）和
macOS 版本。

## 许可证

[MIT](LICENSE)
