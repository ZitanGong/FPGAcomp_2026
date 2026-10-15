# Tang Mega NEO 138K 实时多音色合成器

version:2026.10.15

## 网页音游与实时按键事件更新

- 新增 21 键 TAP 音游、统一判定线与命中特效、专注模式和《欢乐颂》练习谱。
- FPGA 按键变化立即进入事件队列，优先发送时间戳、序号和键位快照；网页同步时钟后按事件发生时间判定。
- 保留全板 104 电极热力图与最新 MPR121 地址映射。音色引擎和触摸输入 RTL 未改。
- 网页需要完整 `web/` 目录；运行 `web/serve.ps1`，用 Chrome/Edge 打开本地页面并 Ctrl+F5 刷新。
- 新版真机音游需要事件固件。`build_events.tcl` 可生成 `impl/pnr/synth21_events.fs`；仓库保留原 `synth21.fs`，本次不发布新位流。

**验收限制：**代码、UART/FIFO 仿真与浏览器测试已通过，但本地新位流的 HDMI 串行器复位 recovery 有 3 个违规端点，最差 −2.342 ns；普通 setup 最差 +0.438 ns。完整时序尚未通过，暂不建议替换稳定固件。

协议、启动和验证步骤见 [事件时间戳与音游说明](docs/event-timing-v2.txt)。

## 分支说明（先看这里）

| 分支 | 内容 | 谁在用 |
| --- | --- | --- |
| `main` | 队友的混合模态钢琴引擎线，各自推进音频合成改动 | 引擎开发 |
| `piano-shared-engine` | 集成分支：共享钢琴引擎 + 脱机曲谱自动演奏 + 蓝牙/串口链路 + 网页控制台 + 触摸板热力图 | **当前主线，板子上跑的位流就在这条分支** |

两条线并行，互不阻塞。要烧板子请取 `piano-shared-engine` 的
`impl/pnr/synth21.fs`，它同时包含频谱显示、外置 I2S、混合模态钢琴、蓝牙串口链路
和 `0x84` 频谱遥测。

## 当前状态（2026-10-15）

- FPGA 侧：频谱显示 + 四音色（正弦/拉杆风琴/拨弦/钢琴）+ 脱机曲谱 + 蓝牙串口控制。
  最新位流零时序违规，最差 setup 余量 +0.062 ns，资源 Logic 38% / Register 21% / CLS 56% / BSRAM 71%。
- 外设侧：自制电容触摸板（104 电极 / 9 片 MPR121）正在按芯片逐块焊接验证，
  用 STM32 + 网页热力图做单芯片测试，验证完再整体接回 FPGA。
- 提醒：当前位流里**没有**触摸代码，而且 J13 的 E14/C15 已经被蓝牙串口占用，
  老触摸板的 SCL/SDA 需要另找两个空脚。早期的 MPR121 触摸弯音 + 两片 74HC595
  点灯那套（`src/touch/`）保留在源码里但未进综合。

## 在本机跑起网页控制台

`web/` 是一个单文件网页（零外链，离线可用），用串口或蓝牙控制合成器，
也能把 STM32 打印的触摸数据画成热力图。

```powershell
cd web
powershell -ExecutionPolicy Bypass -File .\serve.ps1
```

浏览器打开 `http://localhost:8123/`（Chrome 或 Edge）。**不要直接双击 index.html**：
浏览器只在 https 或 `http://localhost` 下允许 Web Bluetooth / Web Serial，
`file://` 打开会被拒绝。机器上没有 Python 也没关系，脚本会退回用 .NET 自带的 HTTP 监听。

数据源有三档：模拟（不上板子也能看界面）、蓝牙 BLE（连 ATK-BLE02，UUID 已内置）、
串口（USB 转 TTL 直连，协议与蓝牙相同）。串口和蓝牙模式下，页面还会顺带识别
触摸板打印的 `T,...` 文本行并画成热力图。

接线、模块 AT 配置和帧格式见 `docs/ble-link.md`。

![控制台](web/preview.png)

## 触摸板全板验证（跟 FPGA 工程无关的独立流程）

整块触摸板 9 片 MPR121、104 个电极全部焊好后，用 STM32 做全板扫描：

| 总线 | FPC2 引脚 | STM32 | 片上地址 |
| --- | --- | --- | --- |
| bus1 | SCL1/SDA1 = pin 3/4 | PB6 / PB7 | U1=0x5A, U2=0x5C, U3=0x5B |
| bus2 | SCL2/SDA2 = pin 6/7 | PB8 / PB9 | U4=0x5A, U5=0x5C, U6=0x5B |
| bus3 | SCL3/SDA3 = pin 9/10 | PB10 / PB11 | U7=0x5A, U8=0x5C, U9=0x5B |

另有 5V（pin 1）、GND（pin 11），以及 PA9 接 USB 转 TTL 的 RX。地址由 ADDR（4 脚）
分别接 GND / VCC / SDA 决定；7 脚那个电阻是 REXT 偏置，不是地址。

STM32 每 100 ms 打印一行 `T,<seq>,108,<v0..v107>`，`v` 是 `(baseline<<2)-filtered`
钳到 0..255 的差值，顺序按芯片排列（U1 ELE0..ELE11、U2 ELE0..ELE11 …）。
网页控制台把这一行画成整块板子的热力图：格子的形状与位置直接来自 PCB 铜箔坐标。

工程在仓库同级的 `D:\Users\new\Desktop\fpga\stm32\STM32_MPR121_595_USB`（未入库），
固件里的芯片表 `USER/heat_chips.h` 由 `tools/epro_layout.py` 生成，改板后重跑一次即可：

```powershell
python tools/epro_layout.py ..\..\ProPrj_fpga_2026-10-15.epro2
```

它同时更新 `web/board-layout.js`（网页画图用）和固件的 `heat_chips.h`。
热力图长什么样见 `web/heatmap-preview.png`。

## 2026-10-14 脱机曲谱自动演奏（SD 卡前置版本）

（蓝牙/串口控制链路见下一节）

## 2026-10-14 蓝牙 / 串口控制链路（ATK-BLE02 透传）

板子第一次可以通过无线改音色、音量、播放状态，并回传演奏信息。用商家资料里的
ATK-BLE02（核心模块 ATK-MW579S），接在 J13 排针上，`docs/ble-link.md` 有接线表和
AT 配置步骤。

- `src/uart/uart_rx.v` / `uart_tx.v`：115200 8N1，16 倍过采样，位时钟用 2^10 定标的
  小数累加器产生（52.5 MHz 下每比特 455.7 个时钟）。
- `src/uart/ble_link.v`：帧格式 `A5 | CMD | LEN | DATA | CRC8`（CRC8 多项式 0x07、
  初值 0，覆盖 CMD..DATA）。下行命令 0x01 音色、0x02 音量、0x03/04/05 播放/暂停/停止、
  0x06 选曲、0x40 PING、0x41 取状态；上行 0xC0 回应、0x81 状态、0x82 琴键位图、
  0x83 播放进度。状态 500 ms 一帧，进度 250 ms 一帧（播放中），琴键变化即发（最小间隔 20 ms）。
- `top.v`：链路命令与面板按键汇总到同一组状态寄存器，链路优先级更高；`paused` 掩码
  寄存一级后再送 21 个声部的 gate 和曲谱 `ce`，避免长组合路径。
- `web/index.html`：单文件控制台（本地 `web/serve.ps1` 起服务），支持模拟 / 蓝牙 BLE /
  串口三种数据源，已内置 ATK-BLE02 出厂的服务 UUID。
- `sim/tb_ble_link.sv`：收帧解析、CRC、命令分发、遥测组帧全覆盖，含坏帧丢弃和超时兜底，
  `sim/run_ble.ps1` 一键跑。

接线：`uart_tx_pin` = E14（J13-1），`uart_rx_pin` = C15（J13-3），模块 3V3 必须接 3.3 V。
模块出厂"串口打包时间"是 100 ms，上板后要用 `AT+UARTTIM=1` 改成 10 ms，否则控制延迟很难用。

构建状态（2026-10-14 20:45）：Logic 38%、Register 21%、CLS 55%、BSRAM 71%、DSP 38%，
**所有时钟域 setup TNS 0.000、hold 0 违规，最差 setup 余量 +0.555 ns、hold +0.181 ns**。
位流 [impl/pnr/synth21.fs](impl/pnr/synth21.fs)，
SHA256 `71B8FB6359994E4B40F7E60C8921243E408A67B189F5E6D1D9DBEB18BAB3AE7A`。

频谱遥测补齐后（2026-10-14 22:30）：Logic 38%、Register 21%、CLS 56%、BSRAM 71%、
仍无时序违规，最差 setup 余量 **+0.062 ns**（音频域 `u_filter/keys → piano_bank` 的 CE
译码，这条一直是全设计最紧的路径，历史上在 +0.002 到 +0.7 ns 之间随布局漂移）。
位流 SHA256 `DCA00FE288A9B4B456E302B4E6546AE4A8214A0AB66C4FA3AD38005A45485E24`。

为拿下这个余量顺带修了两处：`top.v` 里 `paused` 掩码寄存一级再送 21 个声部的 gate/`ce`，
`src/hdmi/spectrum_scope_hdmi.v` 把颜色优先级链切成两级（先寄存像素类别再译码颜色，
画面右移一个像素）。这两处之前分别造成 -0.088 ns（音频域）和 -0.793 ns（pixel_clk 域）的违规。

先用片上 ROM 打通"曲谱 → 自动演奏"，数据来源不碰 SD 卡，合成引擎一行未改。

- `tools/midi_to_song.py`：把 `.mid`（或手写简谱文本）转成定长事件表，
  输出 `rom/song_*.hex`（16 位十六进制一行，`$readmemh` 直接读）+ 可读清单
  `scores/*_events.txt`。事件字：`[63:48] 距下一事件毫秒 [47:40] 音高
  [39:32] 时值(8ms 单位) [31:24] 力度 [23:16] 标志`。音域 C3..B5（MIDI 48..83）
  之外按丢弃处理（Normal No More 的 209 个低音被丢弃，占比 17%）。
- `src/song/song_player.v`：用 `ce`（51.27 kHz）做毫秒计时（每毫秒 51.269 个 ce，
  带分数修正），按事件表驱动 21 位 gate；同毫秒的多个事件在几个时钟内一起触发
  （和弦不会被拉散）。音高仍由现有引擎实时合成，不播放任何录音。
- `src/key/key_long.v`：带消抖的按键，区分短按与长按（1 秒）。短按沿用原功能，
  长按用于切模式与切曲。
- `top.v`：曲谱 gate 与键盘 gate 相或后送进 `audio_core`，所以自动演奏时键盘
  仍可同时弹（人机对照）。

曲目：ROM 里放了 2 首——`rom/song_little_star.hex`（小星星，42 事件/19.2 s，
公有领域）与 `rom/song_normal_no_more.hex`（Normal No More，1014 事件/204 s，
仅供私下试听，公开演示建议换成公有领域曲目）。

**音高映射（两处坑，已修）**

1. 键盘的 74HC165 扫描链不是从 C 开始：`rom/notes.hex` 反推出的物理按键顺序是
   `0=F3 1=G3 2=A3 3=B3 4=C3 5=D3 6=E3 7=F4 …`，所以事件表里的音高序号必须经
   过 `song_player.v` 里的 `key_index()` 置换才能点亮正确的键（同一张表也是频谱
   页标注柱子的表）。
2. 乐器只有 21 个白键：MIDI 的半音（升降号）在白键上没有对应，转换器把黑键折到
   **下方最近的白键**（最多差一个半音），而不是丢弃；越界的低音（C3 以下）才丢弃
   并在报告里给出数量（Normal No More：折 52 个、丢 209 个）。

**板上的操作**

| 操作 | 效果 |
| --- | --- |
| KEY0 短按 | 切音色（不变） |
| **KEY0 长按 1 秒** | SOLO ⇄ AUTO（自动演奏）切换；进 AUTO 从曲首开始 |
| AUTO 下 **KEY1/KEY2 长按** | 切换曲目（1 = 小星星，2 = Normal No More），切换后从头播 |
| KEY1/KEY2 短按 | 音量（不变，播放中同样有效） |
| 曲子放完 | 自动回到 SOLO |

屏幕反馈：AUTO 时屏幕顶边有一条青色横条；右上角数字是当前曲号（1/2）；
底部是播放进度条；频谱柱会跟着曲子动。短按是"松手时生效"，用来和长按区分。

构建状态（2026-10-14 18:25）：Logic 37%、Register 21%、CLS 56%、BSRAM 71%、
setup 余量 **+0.665 ns**、hold +0.181 ns。位流
[impl/pnr/synth21.fs](impl/pnr/synth21.fs)，
SHA256 `A55E1A6813CE7E87781B2CF1D9155259C04FEFB3156915BBAD0C683DEFE67288`。
仿真验证：`sim/tb_song_player.sv`（音符时序、和弦同拍触发、结束标志）通过。

## 2026-10-13 合并队友的混合模态钢琴（v4）

把队友 2026-10-06 的钢琴合成工作（提交 `4f1b6bb`，含已验证位流
`impl/pnr/ao_0_piano_hybrid_v4.fs`）合入当前频谱显示版工程：

- 新增 `src/synth/piano_modal.v`：16 条泛音的混合模态钢琴，逐泛音独立起音与
  双阶段衰减、松键阻尼、小幅短时宽带起音成分，包络与音频乘法在声部内时分复用
  （182 clock/帧）。参数由参考录音拟合而来，为物理键单独生成
  `rom/piano_00..20.hex`，另用 `rom/piano_modes.hex`、`rom/piano_sine.hex`。
  纯 HDL 实时合成，不播放录音。
- `src/synth/synth21.v` / `voice.v`：音色 3 改由 `piano_modal` 出声，逐键传入
  参数表；同时把风琴弯音的乘法与 FCW 加法打进流水寄存器。
- `src/touch/touch_expr.v`：触摸弯音路径增加保留寄存器，修掉该处时序瓶颈。
- 音色 3 的描述随之更新；`rom/timbres4.hex` 里的旧钢琴波表保留为历史数据，
  不再参与发声。

合并后的构建状态（2026-10-14 15:06 由 `gw_sh build.tcl` 生成）：

| 资源 | 用量 | 合并前 |
| --- | --- | --- |
| Logic | 67,486 / 138,240 = 49% | 18% |
| Register | 55,905 / 139,095 = 41% | 7% |
| **CLS** | 58,341 / 69,120 = **85%** | 22% |
| BSRAM | 210 / 340 = 62% | 56% |
| DSP | 162.5 / 298 = 55% | 27% |

时序：setup 最差余量 **+0.002 ns**、hold +0.183 ns（最差路径在音频域：
PT8211 的 `ce` → 声部逻辑/钢琴引擎）。**CLS 85% 与零余量是当前主要约束**：
后续加功能（曲谱指引、SD 卡等）前，建议先把钢琴声部引擎改成"少量共享引擎 +
声部状态进 RAM"，估算可把 CLS 降回 40% 左右并把时序余量恢复到 1 ns 量级。

主位流：[impl/pnr/synth21.fs](impl/pnr/synth21.fs)，
SHA256：`0B583570769DC6B8C699F6DB1784B12781773F4028BE6BE25079E6FD825CEFC4`。

模型推导、拟合对比、限制与复现步骤见
[混合模型说明](docs/piano-hybrid-model.txt)、
[分音区模型说明](docs/piano-register-model.txt)、
[流水线验证说明](docs/timing-pipeline.md)；拟合脚本在 `tools/`，
仿真在 `sim/tb_piano_*.sv` 与 `sim/run_piano.ps1`。

## 2026-10-12 频谱显示版

当前顶层改为按键板音频链路的 21 段柱状频谱显示，MPR121 触摸板和
74HC595 灯板暂时不再参与工程，J13 上原来的触摸/LED/调试引脚已从
顶层约束中移除。频谱通过 HDMI/DVI 输出到显示器，分辨率为
1280×720，显示内容包括：

- 21 个音符频段：C3～B5 的等程整数频率
- 柱状条上下振动，按原始音频采样幅度包络更新
- 柱底显示 131、147、165 … 988 的三位频率数字
- 当前使用统一的青色填充，后续可改为按音区或按音高上色

柱高按实际音频电平定标：每 128 个样本取一次 `|pcm|` 峰值，再
`>>5` 映射到 8 位柱高（单音约三分之一柱高，和弦可填满）。
由于 `synth21.v` 里 `NOTE_GAIN` 对高八度做了衰减（B5 只有低八度的
31%），显示端按八度做了 ×2/×3 补偿；物理模型音色（`timbre==2`）用
的是平坦的 `KS_NOTE_GAIN`，不做补偿。想整体加大/缩小柱高，改
`src/top.v` 里 `peak_level` 的移位和上限即可。

音频采样每 128 个样本向显示域更新一次，约 2.7 ms；柱条使用快速
起音、慢速回落，松键后会保留一段衰减尾迹。构建命令：

```powershell
gw_sh build.tcl
```

输出位流为 `impl/pnr/synth21.fs`。`src/hdmi/spectrum_scope_hdmi.v`
是频谱页实现；`src/hdmi/touch_scope_hdmi.v` 保留为上一版触摸曲线页，
当前顶层不再例化。

### HDMI 时钟修复与可用位流

#### 2026-10-13 音频底噪排查与 J13 I2S 引出

现象：音量调到 0 底噪不变；另有一段与底板电量指示灯闪烁同步的周期性噪声。

定位：闪烁的是**底板 Battery Indicator 四颗电量灯**（PMIC 页 `POWER_IC.kicad_sch`，
丝印 100%/75%/50%/25%，由 U11 IP5310 的 LED1/LED2/LED3 引脚直接驱动）。IP5310
点亮它们产生的毫安级电流台阶打在 `+BATT → VOUT → 5V_PMU → 3.3V` 这条轨上，而
板载 DAC 的 3V3A 与功放的 VBUS_PA 都取自这条轨，于是被耦合进模拟输出。因为与
数字音量无关，所以音量 0 时噪声照样存在。

排查途中曾把 `key_in[1]/key_in[2]`、`dbg_key`、`dbg_err` 从 R17/P16/R18/T18 挪到
J13，后确认闪烁的是电源指示灯而非 FPGA 用户 LED，已全部恢复原引脚。

新增外置 I2S 引出（板载 PT8211 继续工作，两路同源，便于绕开板载功放对比）。
外置这一路走**标准 Philips I2S**（数据比 WS 边沿晚一个 BCK，配 256fs MCLK），
以匹配 PCM5102A 这类模块的默认格式；板载 PT8211 仍是左对齐格式，互不影响：

| 信号 | 引脚 | J13 位置 |
| --- | --- | --- |
| ext_i2s_bclk | D19 | pin 28（SDRAM0_A0） |
| ext_i2s_lrck | E19 | pin 37（SDRAM0_A1） |
| ext_i2s_din | C19 | pin 38（SDRAM0_A2） |
| ext_i2s_mclk | C18 | pin 39（SDRAM0_A3，13.125 MHz = 256 × 51.27 kHz） |

外置 DAC 建议用独立电源供电；若仍从板子取电，这条轨上的 LED/电源噪声会有一部分串进去。

显示器一直"亮蓝灯但黑屏"的原因是 HDMI 时钟不对：显示器锁住了 TMDS
时钟，但像素时序超出它能接受的范围。此前沿用了 `cam_dvi` 例程的
720p60 PLL 参数（带小数分频 `MDIV_FRAC_SEL=1`、`FBDIV=2`），那套参数
在原例程里需要额外的 PLL 动态校准（`PLL_INIT`）才稳定，静态使用会
锁不住或频率不对。现已改为与官方 `hdmi_colorbar` 例程相同的整数分频
写法：`IDIV=1 / FBDIV=1 / MDIV_SEL=15 / MDIV_FRAC_SEL=0 /
ODIV0_SEL=10 / ODIV1_SEL=2`，得到 75 MHz 像素时钟与 375 MHz（5×）
位时钟。

同时修了三点：

- `constraints/hdmi.sdc` 补上像素时钟与 5× 位时钟的显式约束，PnR 会
  在真实频率下优化，当前 setup 余量 +1.18 ns、hold +0.20 ns。
- 柱高改为在按键更新时预算好（`bar_top_r`），既去掉了
  LUTRAM→乘加→比较的长组合路径，也修掉了柱高按 1024 取模溢出的老毛病。
- `dvi_dir_sel`（T14）固定驱动为 1，对应原理图上 DVI/HDMI 的 TX 方向。

可直接烧写的位流：`impl/pnr/synth21.fs`（1280×720@60 Hz，75 MHz 像素时钟）。
合并钢琴之后，这个文件同时包含频谱显示 + 外置 I2S + 混合模态钢琴，SHA256：
`0B583570769DC6B8C699F6DB1784B12781773F4028BE6BE25079E6FD825CEFC4`
（仅频谱版时的 SHA256 为 `778AC89915FC241B25F561BB4033A78C8E351EA282B850E4B694512C76113A38`）。

若要换成 1080p 输出（更贴合 1080p 显示器的原生分辨率），在这一版
基础上做三处改动即可，像素时钟仍是 75 MHz，所以 30 Hz 刷新、时序
余量不变：

- `spectrum_scope_hdmi.v` 绘制坐标整体 ×1.5：`X_START=66`、
  `BAR_PITCH=87`、`BAR_W=63`、`Y_TOP=165`、`Y_BOT=810`、`LABEL_Y=852`、
  面板 `30..1890 / 126..918`、网格 `294/423/552/681` 与 `47/1875`，
  数字间距 12/24 改为 18/36，柱高系数由 `×27>>4` 改为 `×81>>5`。
- `video_timing_ctrl` 例化参数改为 2200×1125、1920×1080、
  hsync 44 / hbp 148 / vsync 5 / vbp 36。
- 想同时把刷新率提到 60 Hz，则 PLL 的 `MDIV_SEL` 改 30（像素
  150 MHz），此时绘图逻辑需要在 6.7 ns 内收敛，可能要再流水一级。

以下为旧触摸灯板版本的接线记录，当前频谱版已不再使用这些引脚：
LED 引脚曾设为 `led_data=C20`、`led_clk=D19`、`led_lat=C19`。
触摸模块说明保留在 [触摸滑条说明](docs/touch-slider.md)。

当前主位流为 [impl/pnr/synth21.fs](impl/pnr/synth21.fs)（`gw_sh build.tcl` 生成，SHA256 见上）。
`ao_0_*.fs` 是 Gowin IDE 流程（`fpga_project1.gprj`）留下的历史位流，其中
`ao_0_piano_hybrid_v4.fs` 是队友的混合钢琴 v4 版本；`src/touch_dbg.rao` 是历史 GAO
调试配置，当前 `build.tcl` 未例化 GAO。

## 2026-10-04 更新

- 新增 `src/touch/touch_expr.v`，使用 MPR121 八路滤波值与基线的差值计算
  连续触摸位置。第一次接触的位置作为锚点，锚点不弯音；之后相对锚点左右
  滑动约对应 ±2 个半音，松手平滑回中。
- 弯音只作用于 `timbre==1` 的 Hammond 拉杆风琴。正弦、拨弦和钢琴模式不读取
  该弯音；原有触摸 LED 功能保持不变。
- 顶层参数 `BEND_GAIN=72` 可调整弯音幅度，设为 0 即关闭。
- 试听位流：[impl/pnr/ao_0_organ_bend_v2.fs](impl/pnr/ao_0_organ_bend_v2.fs)，
  SHA256：`F3785ABE8B2D28F5ECE8510BA98527A4953216204B620CFE29CBA1AB273FBF27`。
- 若高云 IDE 报 `Instantiating unknown module 'touch_expr'`，说明 IDE 仍在使用
  外部修改前的工程文件列表。关闭并重新打开 `fpga_project1.gprj`，或在 IDE 中
  手动把 `src/touch/touch_expr.v` 加入工程后执行 Clean/Rebuild。

## KEY0 音色切换

底板丝印 KEY0（USER_BUTTON0，FPGA 管脚 AA13）每次按下切换一种音色，
约 10 ms 硬件消抖。KEY1（AB13）降低音量，KEY2（Y12）提高音量；
音量共 8 级（0 级静音），上电默认为 5 级。系统使用约 1.25 ms 的 FPGA
上电复位，不再占用实体按键：

0. 正弦
1. Hammond 拉杆风琴（官方 `00 8877 760` 注册）
2. 拨弦乐器（21 路 Karplus–Strong 独立物理模型）
3. 钢琴混合模态音色（16 条泛音、逐泛音独立起音与双阶段衰减，`piano_modal.v`）

四组音色仍以 `4 x 1024` 个地址打包在 `rom/timbres4.hex` 中，但每个地址
同时保存 16 位起音波形和 16 位琴体波形。原有钢琴波表保留为历史数据，当前
音色 3 使用 `piano_modes.hex` 参数表与数学正弦表实时合成。音色 2 不读取波表，而是使用噪声
激励、可调延迟线和反馈阻尼逐样本生成拨弦声。修改模型后运行
`python tools/gen_timbres.py` 可重新生成 ROM；参数出处和工程近似见
`docs/timbre-models.md`。

拨弦音色使用与波表音色分离的平坦响度曲线，并按延迟线长度分配环路损耗，
使高低音区具有接近的按住衰减时间；松键后保留约 1 秒量级的余音尾。

## 2026-10-02 更新

- 将拨弦音色的初始噪声激励右移由 `>>>2` 调整为 `>>>1`。该修改影响音色 2
  的全部 21 个声部，使 C3、F3、B4 等原先偏哑的音恢复正常的起拨亮度与响度；
  正弦、Hammond 风琴和钢琴音色不使用该激励，因此不受影响。
- 对扫描索引 5（D3，`KS_DELAY=348`）使用固定 LFSR 种子 `16'hACE1`，消除了
  第三个测试项后仍残留的 D3 发哑问题。其余音符继续使用
  `16'hACE1 ^ KS_DELAY`。
- 21 个拨弦音已经过主观试听确认恢复正常。当前的验证没有使用音频接口或
  频谱分析，后续仍需通过线路录音检查峰值、基频、谐波、余音衰减和 21 音
  齐奏时的削波情况。
- 已重新生成并更新 `impl/pnr/synth21.fs`。

上述改动位于 `src/synth/voice.v`。当前 D3 修正仍以 `KS_DELAY == 348`
作为测试条件；后续如需继续调整，建议改为给 `voice` 增加每音独立的
`KS_SEED` 参数，避免在算法模块中保留硬编码。

21 个音符还带有按音区变化的 Q1.15 键位响度补偿曲线。低八度全部保留
完整幅度，中八度从 55% 平滑衰减至 46%，高八度从 41% 衰减至 31%。
第 5 级默认总增益同步提高，低八度较上一版再提高约 2 dB，中高八度
实际输出基本维持原听感。该曲线位于 `src/synth/synth21.v`。

按键串行输入：OUT2 接 PMOD0 J9-8（R17），OUT3 接 PMOD0 J9-7（P16）。
