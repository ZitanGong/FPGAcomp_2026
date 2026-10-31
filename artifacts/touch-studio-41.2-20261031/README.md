# Touch Studio 41.2 交付记录

2026-10-31 构建；Tang Mega 138K NEO / GW5AST-LV138PG484AC1/I0；Gowin V1.9.12.03。

中文 HDMI 菜单与触摸位置统一，网页播放不再被回读延迟或余音误阻塞。**电脑 BLE 约 43 秒断线仍未解决**；原生测试及 HCI 0x22 证据见[蓝牙说明](../../docs/BLE-DIAGNOSTICS.md)。本次未下载板卡。

| 内容 | 文件 |
| --- | --- |
| 时序合格位流 | [synth_natural35_touch_studio_41.2.fs](synth_natural35_touch_studio_41.2.fs) |
| 完整工程包（536 个文件） | [TouchStudio-FPGA-41.2.zip](TouchStudio-FPGA-41.2.zip) |
| 交付哈希 | [release.json](release.json) |
| ZIP 文件清单 | [MANIFEST.sha256.json](MANIFEST.sha256.json) |
| 183 个构建输入及物理结果 | [build-result.json](build-result.json) |
| 时序与资源摘要 | [summary.json](summary.json) |
| 完整时序报告 | [synth_natural35_v40.tr](synth_natural35_v40.tr) |
| 物理资源报告 | [synth_natural35_v40.rpt.txt](synth_natural35_v40.rpt.txt) |
| 回归证据 | [validation](validation/) |
| 源码、归档与解压工程核对 | [repository-verification.json](repository-verification.json) |

布局 4／布线 0／高扇出复制开启。Setup **+0.008 ns**、hold **+0.181 ns**、脉宽 **+3.879 ns**，建立／保持违规均为 0。音频 52.5 MHz、像素约 75 MHz，原时钟约束未放宽。建立余量较小，后续任何 RTL／约束修改必须重新验证。

资源：Logic 110243/138240，Register 57574/139095，CLS 65496/69120，BSRAM 325/340，DSP 178.5/298。菜单仍无整屏帧缓存、保持八拍视频延迟；混音独热选择和钢琴模型地址预取保持采样时刻。18 项 RTL、14 项网页回归通过；Android 1.7 APK 与原验证版本逐字节一致。

位流 SHA-256：`43f95e5da13e82f7c3ee04df11c49f7aaeea7d894d9bd8cfda3ce4a8f3113847`。

ZIP SHA-256：`7a2d29657c6d7a39adb06ab7ec7f75dede2d416977daf8cc40f85e86f6146ede`。

ZIP 已逐文件验证哈希并解压检查 GUI 项目。解压后打开 `fpga_v40.gprj`；位流在 `impl/pnr/synth_natural35_v40.fs`。重建使用 `python tools/rebuild_touch_menu_release.py`，原始物理脚本中的本机绝对路径只作溯源。历史交付保留在[首版目录](../touch-studio-20261031/README.md)。

HDMI 图片是 HDL 仿真输出。真实 HDMI 锁定、触摸与听感仍待实板验证；网页模拟测试不代表蓝牙链路稳定。原始 PC 蓝牙日志与 ETL 不包含在交付包中。
