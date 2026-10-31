# 弦域 Touch Studio · FPGA 触摸菜单

本工程将触摸板的分级设置菜单、HDMI 参数界面、ADSR 图形编辑和 35 音独立微调接入原有四音色／十指演奏系统。原 BLE 网页沿用 Touch Studio 的视觉风格，保留演奏、曲库、音游及效果控制。

本分支发布已通过时序检查的 Touch Studio 工程，基于 `app优化` 分支，包含十指触摸、42 LED、贴膜响应和 Android 1.7 更新。完整操作见 [触摸菜单说明](docs/TOUCH-MENU.md)，本次变更见 [更新日志](CHANGELOG.md)。尚未下载到板卡。

| 下载／查看 | 文件 |
| --- | --- |
| 已通过时序检查的 FPGA 位流 | [synth_natural35_touch_studio_41.2.fs](artifacts/touch-studio-41.2-20261031/synth_natural35_touch_studio_41.2.fs) |
| 41.2 完整交付包，包含源码、综合网表和验证记录 | [TouchStudio-FPGA-41.2.zip](artifacts/touch-studio-41.2-20261031/TouchStudio-FPGA-41.2.zip) |
| Android 1.7 | [xianyu-native-v1.7.apk](android/dist/xianyu-native-v1.7.apk) |
| 时序、资源与交付哈希 | [交付索引](artifacts/touch-studio-41.2-20261031/README.md) |

## 41.2 交付状态

中文 HDMI 卡片、统一触摸坐标及网页播放修正已完成，位流通过现有时序约束；18 项 RTL 回归和 14 项网页回归通过。菜单坐标增加预计算级，复用原 RGB 延迟级，保持总计八拍；混音采用独热选择，钢琴模型地址在原有换入阶段预取，输出时刻及 PCM 逐周期一致。[上一版交付](artifacts/touch-studio-20261031/README.md)保留作对照。

电脑 BLE 已由 Windows 原生只接收测试复现约 43 秒断线，HCI 原因码为 **0x22：LL 应答超时**，当前尚未解决。详见[诊断证据](docs/BLE-DIAGNOSTICS.md)。网页误暂停修正不等于修复底层蓝牙。

## 打开工程

- 开发板：Tang Mega 138K NEO；器件：GW5AST-LV138PG484AC1/I0。
- Gowin IDE：V1.9.12.03；打开 fpga_v40.gprj，顶层 top_natural35_board。
- 完整复现交付版本：在本目录运行 `python tools/rebuild_touch_menu_release.py`。脚本的 Gowin 安装路径在 tools/build_natural35.py 内，可按本机安装位置调整。
- 本次交付记录位于 `artifacts/touch-studio-41.2-20261031/build-result.json`。本机重建记录位于 `sim_out/touch-menu-build/build-result.json`，位流输出为 `impl/pnr/synth_natural35_v40.fs`。只有 qualified: true 才表示该次构建满足现有约束。
- 完成后用 `python tools/report_touch_menu.py` 生成资源／时序摘要，`python tools/package_touch_menu.py` 导出经过哈希核对的工程包。

本次交付采用布局算法 4、布线算法 0、高扇出资源复制开启，IDE 已配置相同选项。重建入口会先综合，再用这组物理选项布局布线，确认时序后导出。`build_natural35.tcl` 保留本次综合时的原始内容用于哈希溯源；直接执行底层 `build_touch_menu.py` 的完整流程会使用其中旧的复制关闭选项，不是交付复现入口。

分步复现：先执行 `python tools/build_touch_menu.py --syn-only`，再运行 `python tools/try_touch_menu_physical.py --place 4 --route 0 --replicate 1`。脚本核对综合网表和源码记录后才开始布局布线，结果写入独立的 `sim_out/physical-final-时间戳/pnr-result.json`。仅当 `qualified` 为 true 时，使用 `python tools/try_touch_menu_physical.py --adopt 对应的pnr-result.json路径` 导出到工程，再运行报告和打包脚本；导出前会备份原位流和报告。

41.2 交付检查：setup +0.008 ns，hold +0.181 ns，脉宽 +3.879 ns；建立／保持时序违规端点均为 0。建立余量较小，任何后续 RTL／约束改动必须重新验证。资源：Logic 110243，Register 57574，CLS 65496，BSRAM 325，DSP 178.5；完整摘要位于 [summary.json](artifacts/touch-studio-41.2-20261031/summary.json)。Android 1.7 沿用原验证安装包，哈希再次核对。

运行 `python tools/check_gui_project.py` 检查工程结构、物理选项和 183 个构建输入哈希；本机重建后用 `--manifest sim_out/touch-menu-build/build-result.json` 指定新记录。`impl/` 和 `sim_out/` 是忽略的本机构建目录；原始交付 ZIP 保留完整输出、综合网表和原始测试记录。

完整 ZIP 解压后，位流位于 `impl/pnr/synth_natural35_v40.fs`，文件哈希清单为 `MANIFEST.sha256.json`。无需再次编译即可使用该位流。

## 打开网页

推荐下载 [TouchStudio-Web-41.2.zip](artifacts/touch-studio-web-41.2/TouchStudio-Web-41.2.zip)，完整解压后双击 `Start-Touch-Studio.cmd`。启动器校验文件并自动打开新端口、新路径的网页，无需 Python；保留启动窗口，按 Ctrl+C 结束。它避免从多个同名工程目录中选错网页，也不会复用已有服务器。无需连接蓝牙即可导出诊断，确认 `version` 为 `touch-studio-41.2` 后再测试。详见[独立包说明及验证](artifacts/touch-studio-web-41.2/README.md)。

在本目录运行 `python -m http.server 8138 --bind 127.0.0.1 --directory web`，打开 http://127.0.0.1:8138/natural35.html。设备页可以选择模拟预览；模拟模式不发声。实际 BLE 连接使用支持 Web Bluetooth 的浏览器。

Android 原生版在 `android/dist/xianyu-native-v1.7.apk`。演奏页进入「键位设置」，长按拖动两格互换；也可以依次点选两格。取消保留原布局，保存后启用新映射。此功能改变手机音垫，不改变实体传感器的位置映射。

生产顶层默认开启 0.05 mm 贴膜响应档；所有三种布局及音乐播放的 LED 均使用 C3–B5 的 21 个白键。钢琴／拨弦的触摸表情模式使用十二平均律逐半音换音，正弦／风琴保留连续滑音。

## 验证

Icarus Verilog 12：tools/check_touch_menu.py 检查菜单、调音、协议与显示计算；tools/check_menu_board.py 检查顶层十指和菜单；tools/check_menu_hdmi.py 逐像素检查 HDMI 菜单渲染。前者与 HDMI 脚本支持 IVERILOG_BIN 环境变量；顶层脚本内配置仿真器与 Gowin primitive 路径。

`tools/check_film_led.py` 检查贴膜触点、力度曲线、LED 串行链、音频逐样本一致性、十指手势逐周期一致性与视频同步。整板脚本也覆盖 C2–B6 的 60 个半音、十路钢琴／拨弦发声和逐步重新起音。

`tools/check_mpr_film.py` 检查两档传感器阈值在 108 个电极上的实际 I²C 写入，并覆盖芯片及总线故障恢复。

网页回归：`python tools/check_studio_web.py`。Android 构建：`android/build-native.ps1`；测试：`android/test-native.ps1 -RunOnEmulator`，只使用指定的 emulator-5556，不安装到真实手机。测试结果和安装包哈希位于 `android/dist`。

实板下载、HDMI 锁定及触摸／听感验收另行进行；本轮交付工程与位流。
