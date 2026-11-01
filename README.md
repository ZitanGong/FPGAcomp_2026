# 弦域 Touch Studio 42 · 脱机 LED 练习

本版基于 `7260d0c`（41.2），保留已修正的中文 HDMI 菜单、统一触摸坐标、四音色十指演奏、贴膜响应和 C3–B5 LED。在此基础上增加 FPGA 本地曲谱指引、辅助节拍、双灯判定、在线 MIDI 下载和缓存。Android 更新到 1.8，网页为 42。

## 使用

- 网页：双击 [Start-Practice.cmd](Start-Practice.cmd)，打开 `http://127.0.0.1:8142/natural35.html`，进入「03 曲谱」。启动器需要 Python 3.10+；普通静态服务器没有在线下载接口。
- Android：[xianyu-native-v1.8.apk](android/dist/xianyu-native-v1.8.apk)，进入「曲谱」→「在线曲库 / 脱机练习」。沿用经授权的原调试签名，可覆盖同签名旧版；私钥不打包。
- 板卡：使用本版 [位流](impl/pnr/synth_natural35_v40.fs)。触摸右上角 →「练习」→ 选曲/速度 →「开始继续」，抬手开始四拍预备。
- 完整说明：[脱机练习与在线曲谱](docs/OFFLINE-PRACTICE.md)；[触摸菜单](docs/TOUCH-MENU.md)；[新增协议](docs/PRACTICE-PROTOCOL.md)；[更新日志](CHANGELOG.md)。

每键左灯提示应该按、右灯表示实际按，固定 C3–B5。HDMI 显示节拍和偏早/偏晚/漏音。跟弹由实际触摸发声；手机断开后计时仍继续。3 首内置练习常驻；下载槽最多 1024 个事件，断开手机保留、断电清除。

在线源接入 Mutopia 首批4首公共领域 MIDI，下载后先看音域/音轨/片段适配，再传入。文件 SHA-256、逐帧 CRC8、整谱 CRC16、token 和顺序确认齐备；板卡完整校验后才显示可用。支持 MIDI/JSON 导入。四点节拍采用统一四拍分组，当前不显示原谱拍号。

## 工程与重建

器件：Tang Mega 138K NEO / GW5AST-LV138PG484AC1/I0。Gowin IDE V1.9.12.03 打开 [fpga_v40.gprj](fpga_v40.gprj)，顶层 `top_natural35_board`。本轮没有下载到实板。

完整复现：`python tools/rebuild_touch_menu_release.py`。Gowin 路径在 `tools/build_natural35.py` 内可调整。脚本先综合，再以布局4、布线0、高扇出复制开启做物理构建，只有原约束下时序通过且源码/网表哈希匹配才导出。底层 `build_natural35.tcl` 保留综合时的原始配置用于溯源，完整复现请用上述入口。

分步流程：

```powershell
python tools/build_touch_menu.py --syn-only
python tools/try_touch_menu_physical.py --place 4 --route 0 --replicate 1
# 检查该次 pnr-result.json 的 qualified=true，再替换下面路径
python tools/try_touch_menu_physical.py --adopt sim_out/physical-final-时间戳/pnr-result.json
python tools/report_touch_menu.py
python tools/check_gui_project.py --manifest sim_out/touch-menu-build/build-result.json
python tools/package_touch_menu.py
```

位流输出 `impl/pnr/synth_natural35_v40.fs`。最终时序、资源和哈希在 [summary.json](sim_out/touch-menu-build/summary.json) 与 [build-result.json](sim_out/touch-menu-build/build-result.json)。交付 ZIP 包含源码、网表、位流、APK、网页和回归证据，附 `MANIFEST.sha256.json`；可直接使用位流，无需重建。打包器拒绝未通过时序、源码变化、过期测试记录或签名私钥。

资源设计采用共享同步曲谱读取端口、无 RAM 复位、原有字库空闲编码位和既有八拍视频流水线；内置曲目使用无损 16bit 编码，上传曲目仍为 64bit。判定时间戳缩为 8bit 模计数并使用平衡计数树，覆盖回绕与 21 键同时击键。没有增加 HDMI 帧缓存，没有降低音频/像素时钟或放宽约束。新增功能的实际资源变化见摘要，不能将结构优化等同于总占用减少。

2026-11-01 最终构建 `physical-final-20261101-005009` 已通过，音频 52.5MHz、像素约 75MHz。建立余量 **+0.004ns**、保持 **+0.181ns**、脉宽 **+3.879ns**，建立/保持违规均为 0，恢复/移除检查无报告项。最紧路径在 HDMI 菜单背景绘制，建立余量仅 4ps，后续任何修改都需重新综合与布线验证。原有 `hdmi_clk_d` 普通布线告警仍保留；本版没有增加或放宽时序例外。

| 资源 | 最终占用 / 器件总量 | 相对 41.2 净变化 |
| --- | ---: | ---: |
| Logic | 112034 / 138240 | +1791 |
| Register | 58878 / 139095 | +1304 |
| CLS | 65940 / 69120 | +444 |
| BSRAM | 330 / 340 | +5 |
| DSP | 179 / 298 | +0.5 |

内置曲谱 ROM 通过无损压缩从 4 块 BSRAM 降至 1 块；本轮新增上传槽和其他功能后，全工程最终为 330 块。位流 SHA-256：`7fcf16c3350d83bc4c79de174920d3002fb7b2b15743c9d45ad9013b2ed7fce5`。尚未烧板或完成真实 BLE/HDMI 验收。

## 验证

| 范围 | 命令 |
| --- | --- |
| 练习引擎、CRC、顺序/重试、交错和弦、真实 UART | `python tools/check_practice.py` |
| 菜单/单音微调/显示计算 | `python tools/check_touch_menu.py` |
| 整板十指/菜单/60半音/练习仅实体发声 | `python tools/check_menu_board.py` |
| HDMI 七帧、80处文字、双灯/节拍位置 | `python tools/check_menu_hdmi.py` |
| 贴膜、595双灯、音频/视频流水线 | `python tools/check_film_led.py` |
| 108电极、两档阈值与 I²C 故障恢复 | `python tools/check_mpr_film.py` |
| 原网页14项回归 | `python tools/check_studio_web.py` |
| 实际 MIDI、Java/JS一致性、可靠上传 | `python tools/check_practice_clients.py` |
| Android构建与专用模拟器 | `android/build-native.ps1`；`android/test-native.ps1 -RunOnEmulator` |

仿真器 Icarus Verilog 12，默认工具位于相邻 `tmp/`；部分脚本支持 `IVERILOG_BIN`。Android 使用 JDK21、SDK35、Build Tools35.0.0，可用构建参数指定路径。工具链和签名私钥不随包分发。

测试包含模拟器真实 UI/下载器和模拟板卡确认，不能代替真实 BLE/HDMI/音准/贴膜手感验收。原电脑 BLE 约43秒断线问题仍记录为未解决，见 [诊断证据](docs/BLE-DIAGNOSTICS.md)；曲谱已传入后的脱机练习不依赖该链路。
