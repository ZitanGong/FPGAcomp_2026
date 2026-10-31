# Touch Studio 交付记录

发布日期：2026-10-31；构建日期：2026-10-30。器件为 Tang Mega 138K NEO / GW5AST-LV138PG484AC1/I0，工具为 Gowin V1.9.12.03。

| 内容 | 文件 |
| --- | --- |
| 时序合格位流 | [synth_natural35_touch_studio.fs](synth_natural35_touch_studio.fs) |
| 原始完整交付包 | [TouchStudio-FPGA-20261030-233851.zip](TouchStudio-FPGA-20261030-233851.zip) |
| 交付文件 SHA-256 | [release.json](release.json) |
| 原始 ZIP 内 512 个文件的 SHA-256 | [MANIFEST.sha256.json](MANIFEST.sha256.json) |
| 构建来源、181 个输入哈希与物理选项 | [build-result.json](build-result.json) |
| 时序／资源摘要 | [summary.json](summary.json) |
| 完整时序报告 | [synth_natural35_v40.tr](synth_natural35_v40.tr) |
| 物理资源报告 | [synth_natural35_v40.rpt.txt](synth_natural35_v40.rpt.txt) |
| RTL／网页／Android 验证记录 | [validation](validation/) |
| 仓库输入、位流及测试来源核对 | [repository-verification.json](repository-verification.json) |
| Android 1.7 | [xianyu-native-v1.7.apk](../../android/dist/xianyu-native-v1.7.apk) |

建立／保持时序违规端点均为 0；最小余量分别 +0.046 ns、+0.152 ns，脉宽 +3.879 ns。布局 4／布线 0，高扇出复制开启。位流 SHA-256：

```text
a5719b725010215bae50cc6142b6a9e44a18e64b93f548fdfc5a39d59d5731c0
```

ZIP 原样保留原始交付，含综合网表、构建脚本、源文件与原始日志。`MANIFEST.sha256.json` 用于校验 ZIP 内文件；仓库根目录另有更新日志和入口文档整理。181 个 FPGA 构建输入与合格位流对应版本逐字节一致，Git 配置保留文件换行字节。

本机重建使用 `python tools/rebuild_touch_menu_release.py`。原始验证记录中的 Windows 工具路径用于溯源；在其他电脑运行仿真／构建时按根 README 配置工具路径。无需重新编译即可使用这里的 FS。

没有进行板卡下载。真实手机 BLE、HDMI 锁定、音准和贴膜手感仍需实板验证。功能范围和操作见 [触摸菜单说明](../../docs/TOUCH-MENU.md)。
