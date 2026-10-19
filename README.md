# Tang Mega NEO 138K 触控坐标钢琴

分支：`10.19映射`。2026-10-19 当前工程快照，适用 Tang Mega NEO Dock 31005 / GW5AST-138B。

三条并行 I²C 总线采集 9 颗 MPR121、104 块有效电极。根据相对电容强度与电极中心位置计算局部加权质心，最多跟踪四个分离触点；逐触点低通及静止锁定后，映射到 C3～B5 的 7×3 音区。HDMI 左上显示电极热力图，右上显示最终坐标和音区；下半显示音频活动柱，柱图不是 FFT 频谱。

本分支保留构建和运行所需文件，仅附最新 v4 位流；测试源码、仿真日志、历史位流及工具中间产物保留在原本地工作区，不纳入此分支文件树。

## 下载与构建

已生成位流：[synth21_touch_centroid_v4.fs](impl/pnr/synth21_touch_centroid_v4.fs)，大小 **42,234,794 字节**。

```text
SHA-256: 6239f673773afbd2a1704fcda9cb3902f8efa12d914ea58b7379f3f5ad2ce1b8
```

Gowin Programmer 扫描确认 **GW5AST-138B**，选择 **SRAM Program** 下载该文件。SRAM 程序断电后丢失。本版尚未实板验证；历史已验证版本仍在仓库原分支和原本地文件中。

重新构建使用 **Gowin V1.9.12.03**，器件 **GW5AST-LV138PG484AC1/I0**。在工程根目录运行：

```powershell
& 'E:\Program Files\Gowin\Gowin_V1.9.12.03_x64\IDE\bin\gw_sh.exe' build.tcl
```

按本机位置修改工具路径。`build_touch_hdmi.tcl` 为相同构建入口；也可用 IDE 打开 [fpga_project1.gprj](fpga_project1.gprj)。输出统一为 `impl/pnr/synth21_touch_centroid_v4.fs`。保留 `impl/fpga_project1_process_config.json`，其中包含顶层、输出名称和 CPU/SSPI 引脚复用设置。不要只复制 `src/`，ROM 和约束也是必需文件。

## 触摸与音频接线

触摸板使用 PMOD0 / J9。按接口 1 脚标记确认方向：

| 信号 | 触摸板 FPC2 | FPGA J9 | FPGA 球位 |
| --- | --- | --- | --- |
| SCL1 | 3 | 11 | P19 |
| SDA1 | 4 | 12 | R19 |
| SCL2 | 6 | 9 | T21 |
| SDA2 | 7 | 10 | U21 |
| SCL3 | 9 | 7 | P16 |
| SDA3 | 10 | 8 | R17 |
| GND | 11 | 3 或 4 | 地 |

FPC2-1 沿用已验证的 **5 V VIN** 供电，板上稳压后的 I²C 上拉为 **3.3 V**。J9-1/2 是 3.3 V，J9-3/4 是地。IRQ 本版不接，采用持续轮询。三条总线每条挂地址 0x5A、0x5B、0x5C，扫描速率 200 kHz。原 74HC165 外接键盘端口已由触摸板占用，断开原键盘及 STM32 对同一 I²C 总线的驱动。

| 音频/串口连接 | J13 | FPGA 球位 / 端口 |
| --- | --- | --- |
| PCM5102 BCK | 37 | D19 / `ext_i2s_bclk` |
| PCM5102 LCK / LRCK | 38 | E19 / `ext_i2s_lrck` |
| PCM5102 DIN | 39 | C19 / `ext_i2s_din` |
| PCM5102 SCK / MCLK | 40 | C18 / `ext_i2s_mclk` |
| 蓝牙 RX ← FPGA TX | 1 | E14 / `uart_tx_pin` |
| 蓝牙 TX → FPGA RX | 3 | C15 / `uart_rx_pin` |
| GND | 12 | 地 |

PCM5102 输出接有源音箱。外接标准 I²S 已开启，左右声道相同，32 位槽内发送 16 位有符号样本；板载 PT8211 使用独立的右对齐发送器，仍保留输出。PCM5102 的 SCK 必须支持外部 MCLK 输入，先确认模块没有将该脚短接到地。供电、FMT/XSMT 等设置见 [PCM5102 联调](docs/pcm5102-bringup.md)；蓝牙底板与裸模块的供电区别见 [蓝牙说明](docs/ble-link.md)。

HDMI 使用板载接口，输入参考时钟为 **V22 / 50 MHz**；处理域使用内部 OSC，标称 **52.5 MHz**。所有球位以 [neo31005.cst](constraints/neo31005.cst) 为准。

## 演奏与网页

上电后先不触摸，等待九个芯片状态灯全绿。默认钢琴、音量 5，自动演奏关闭，触摸面板即可发声。

- 坐标原点在左下，X 向右、Y 向上；从左至右为 C～B，从下至上为第 3、4、5 八度，见 [音区图](web/touch-piano-map.svg)。
- KEY0 短按切换音色，长按约 1 秒进入或退出自动演奏。
- KEY1 / KEY2 短按减小 / 增大音量；自动演奏时长按切换曲目。
- 触摸演奏当前接入钢琴模式；网页切换到其他音色后需重新选择钢琴并停止自动演奏。

启动网页控制台：

```powershell
cd web
powershell -ExecutionPolicy Bypass -File .\serve.ps1
```

Chrome/Edge 打开 `http://localhost:8123/`，支持 ATK-BLE02 或串口控制音色、音量与曲谱播放，详见 [网页说明](web/README.md)。FPGA 自行采集触摸并合成声音，不依赖网页；网页热力图仍需要外部 STM32 的触摸文本数据，本分支不包含 STM32 固件。

## 坐标处理与工程组织

`p=clamp((baseline<<2)-filtered,0,255)` 是相对电容强度，未标定为物理压力。局部 `p>4` 的电极直接按 `Σ(p*x)/Σp`、`Σ(p*y)/Σp` 加权，不将每块电极固定绑定一个音符。几何表按实际采集槽号组织，不能用电极 E 编号减一代替。

坐标空间为 `0..1023 × 0..575`，电极中心范围为 X=17..1006、Y=17..558。质心只能落在参与电极中心的凸包内，不会自动外推到精确的四个边角；单电极强度也不能恢复其内部任意二维位置。距离过近的手指可能被合并。

滤波后普通静止锁定窗为每轴 12 单位，弱触局部强度和小于 40 时使用 32 单位；连续 3 次更新超界才进入移动，停稳 6 次更新后重新锁定。小于锁定窗的有意移动可能被忽略。顶层 `TOUCH_*` 参数可调，松手、故障或数据过期会撤销有效位。

| 路径 | 内容 |
| --- | --- |
| `src/top.v`、`src/audio_core.v` | 顶层控制与音频通路 |
| `src/touch/` | I²C 采集、加权质心、触点跟踪与音高平滑 |
| `src/synth/`、`src/audio/` | 合成、包络、混音、I²S / PT8211 发送 |
| `src/hdmi/` | 像素流水线、热力图、坐标图与 TMDS |
| `src/uart/`、`web/` | 蓝牙/串口协议及网页控制台 |
| `rom/`、`constraints/` | 波形、参数、曲谱、几何 ROM 与引脚/时序约束 |
| `tools/gen_touch_*.py` | 由现有布局生成触摸几何与显示 ROM |

直接构建不需要 Python。修改几何后，可运行 `tools/gen_touch_hdmi_map.py`、`tools/gen_touch_piano_map.py`、`tools/gen_touch_grid.py`；其中热力图生成需要 Pillow。生成器以 `web/board-layout.js` 为输入，相关 ROM 已随工程提供。

## 验证状态

2026-10-19 已在原工作区完成 **40 项功能仿真**与综合、布局布线、位流生成，包含绿色到黄色强度 32～64、各路独立 ±3 波动、四触点、滑动、释放重按、音频字与 HDMI 像素检查。在该有界噪声测试中静止坐标保持不变，不代表任意实际噪声下均不抖动。本精简分支不附测试文件及逐项日志，构建摘要见 [BUILD_V4](docs/BUILD_V4.md)。

普通数据 setup **+0.965 ns**、hold **+0.181 ns**，处理域 Fmax **55.300 MHz**，满足 52.5 MHz；既有 **3 个 HDMI OSER10 复位 recovery 端点尚未闭合，最差 −3.222 ns**，另保留 PR1014 输入时钟通用布线告警。本版未实板验证，不能标为全部时序通过。

音频标称采样率 **52.5 MHz / 1024 = 51,269.53125 Hz，非 48 kHz**。内部 OSC 的绝对误差和温漂、模拟声音总延迟及底噪均待实测。21 路独立声部状态与最多四个可靠分离触点是不同指标；钢琴采用 **7 个并行引擎 × 每引擎 3 份上下文**，不能称作 21 份同时计算的完整钢琴引擎。
