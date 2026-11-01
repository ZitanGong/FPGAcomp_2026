# Touch Studio 42 · 2026-11-01 早间交付

本分支发布 2026-11-01 01:41:56 生成的原始交付包，基于 `7260d0c`（41.2）。608 个交付文件与原包逐字节一致，保留早间版本的源码、位流、Android 1.8、网页 42 和验证证据。

分支：`feature/touch-studio-42-morning-20261101`。

| 内容 | 入口 |
| --- | --- |
| 原始完整工程 ZIP | [TouchStudio-Practice-42-20261101-014156.zip](TouchStudio-Practice-42-20261101-014156.zip) |
| 可下载位流 | [synth_natural35_v40.fs](../../impl/pnr/synth_natural35_v40.fs) |
| Android 1.8 安装包 | [xianyu-native-v1.8.apk](../../android/dist/xianyu-native-v1.8.apk) |
| 网页启动器 | [Start-Practice.cmd](../../Start-Practice.cmd) |
| 更新日志 | [CHANGELOG.md](../../CHANGELOG.md) |
| 使用说明 | [OFFLINE-PRACTICE.md](../../docs/OFFLINE-PRACTICE.md) |
| 原始逐文件哈希 | [MANIFEST.sha256.json](MANIFEST.sha256.json) |
| 交付哈希与版本 | [release.json](release.json) |
| 时序与资源 | [summary.json](../../sim_out/touch-menu-build/summary.json) |
| 本次发布核对 | [repository-verification.json](repository-verification.json) |

主要更新：触摸菜单选曲与速度控制、FPGA 本地计时、C3–B5 目标/实按双灯、节拍及早晚/漏音提示；Mutopia 在线 MIDI 下载、本地缓存、音域适配、可靠蓝牙上传。原始更新日志包含具体行为和限制。

原构建通过既有约束：setup +0.004 ns、hold +0.181 ns、脉宽 +3.879 ns，建立/保持违规 0/0；Logic 112034、Register 58878、CLS 65940、BSRAM 330、DSP 179。本次仅归档发布，未重新综合布线或下载到板卡。真实 BLE/HDMI 验收仍待进行，原电脑约 43 秒蓝牙断线问题仍未解决。

编译中间缓存、Android SDK、模拟器及签名私钥不发布。源码、测试入口、最终网表、时序报告和原回归记录均保留；物理构建日志中的本机路径用于溯源。重建入口为 `python tools/rebuild_touch_menu_release.py`。
