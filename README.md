# Tang Mega NEO 138K 实时多音色合成电子乐器

更新日期：2026-10-17。本分支 **`touch-hdmi-v3-20261017`** 基于本地 `piano-shared-engine` 的 `8d8f0c4`，保存当前触摸板直连 FPGA、HDMI 热力图与外接 DAC 的工程快照。远端集成分支后续的节奏练习提交未合入此快照。

**当前版本为v5／200 kHz，用户本轮上板反馈“没有问题”；v4／100 kHz保留作回退对照。触摸尚未接入音频引擎，独立音频控制通路尚未开始实现，尚未证明控制到音频输出总延迟 ≤10 ms。**

## 当前功能与验证状态

| 项目 | 当前状态 |
| --- | --- |
| 硬件 | Tang Mega NEO 138K / 31005 Dock、9 颗 MPR121、PCM5102、漫步者 MR4 有源音箱 |
| 电容采集 | 三个 I²C 硬件扫描器并行，每路顺序轮询 0x5A、0x5B、0x5C，共108路数据、104块实际电极 |
| HDMI | 左上四分之一显示热力图；右上空白；下半保留21根音频活动柱 |
| 外接音频 | 标准 I²S → PCM5102 → MR4，现有硬件链路已由用户跑通 |
| 原有功能 | 保留多音色实时合成、脱机曲谱自动演奏、板载按键、蓝牙/串口控制 |
| 原外接键盘 | 顶层已移除 74HC165 外接键盘端口，PMOD0 改接触摸板 |
| 触摸演奏映射 | 未实现；目前不触发音符、和弦、滑音或颤音 |
| v2 实机反馈 | HDMI 已能显示热力图；大面积覆盖有时出现芯片红灯，偶尔需重新插接才恢复 |
| v3 验证 | 功能仿真和 Gowin 全流程构建通过；用户反馈本次手掌覆盖全绿、无错误 |
| v4 验证 | 100 kHz，28字节快速读取+周期性完整读取；仿真与构建通过，用户反馈正常、灯全绿、回落正常 |
| v5 验证 | 三路扫描器200 kHz，采集策略沿用v4；5项当前配置仿真及Gowin构建通过，用户本轮反馈“没有问题” |

下半柱图基于音符门控和 PCM 幅度包络，**不是 FFT 实时频谱**，不能单独作为赛题独立谱峰数量的验证依据。

## 下载文件与上板步骤

| 位流 | 用途 |
| --- | --- |
| [synth21_touch_hdmi_v5_200k.fs](impl/pnr/synth21_touch_hdmi_v5_200k.fs) | 当前200 kHz版本，本轮实机反馈无问题 |
| [synth21_touch_hdmi_v4_100k.fs](impl/pnr/synth21_touch_hdmi_v4_100k.fs) | 第2步：100 kHz缩短读取；本轮实机正常，保留作回退对照 |
| [synth21_touch_hdmi_v3.fs](impl/pnr/synth21_touch_hdmi_v3.fs) | 保留的100 kHz稳定性诊断对照版 |
| [synth21_touch_hdmi_v2.fs](impl/pnr/synth21_touch_hdmi_v2.fs) | 保留用于回退的显示对照版，仍有触摸掉线问题 |
| [synth21.fs](impl/pnr/synth21.fs) | 原音频/键盘版，与当前触摸版接线不同 |

第一版 `synth21_touch_hdmi.fs` 已反馈 HDMI 无信号，不作为本分支交付文件。

1. 断电，拔掉原外接键盘，断开 STM32 到触摸板的六根 I²C 信号线，按下表连接触摸板。
2. 保留 PCM5102 和蓝牙接线，连接下载器与 HDMI，上电时先不要碰面板。
3. Gowin Programmer 扫描确认 **GW5AST-138B**，选择 **SRAM Program** 下载 v5_200k，先不覆盖 Flash。若表现异常，使用保留的 v4_100k 对比。
4. 下载后保持供电。SRAM 程序断电丢失，重新上电后须再次下载。等九灯全绿，再轻触、滑动和手掌覆盖测试。
5. 触摸目前不发声。长按板载 **KEY0 约1秒**启动原自动演奏，检查 PCM5102 声音与柱图。KEY0 短按切音色，KEY1/KEY2 短按调音量，自动演奏时长按 KEY1/KEY2 切曲。

v3 大小 **42,234,794 字节**，SHA-256：

```text
c9d15226dcf945adc41d069be072b82aa68815a1201101bc10c4d0c7151701b8
```

v4_100k 大小 **42,234,794 字节**，SHA-256：

```text
debf9312971c01d91a355a81f2f9d6e2ceb2b8256733542c7acbb88c06d937c5
```

v5_200k 大小 **42,234,794 字节**，SHA-256：

```text
5191d355482fd0c6269557f3a92641f299659d719b5f36bc860c97bf50867384
```

详细说明：[v5 200 kHz测试](docs/touch-hdmi-v5-200k.md)、[v4 快速读取](docs/touch-hdmi-v4-100k.md)、[v3 诊断与测试](docs/touch-hdmi-v3.md)、[接线及历史联调](docs/touch-hdmi-bringup.md)、[PCM5102 联调](docs/pcm5102-bringup.md)。

## 接线

### 触摸板：PMOD0 / J9

按板上1脚标记确认方向，不要仅凭插座朝向判断编号。

| 信号 | 触摸板 FPC2 | FPGA J9 | FPGA 球位 |
| --- | --- | --- | --- |
| SCL1 | 3 | 11 | P19 |
| SDA1 | 4 | 12 | R19 |
| SCL2 | 6 | 9 | T21 |
| SDA2 | 7 | 10 | U21 |
| SCL3 | 9 | 7 | P16 |
| SDA3 | 10 | 8 | R17 |
| GND | 11 | **3 或4** | 地 |

FPC2-1 沿用已验证的 **5 V VIN** 供电，板上稳压后的 I²C 上拉为 **3.3 V**。**J9-1/2 是3.3 V，J9-3/4 才是地；不要把5 V接入信号。** IRQ 本版未接，持续轮询。J9-5/6 仍为原调试输出，本次不接触摸板。

PMOD0 与 SDRAM1 及部分 CPU/SSPI 功能复用；本工程未使用 SDRAM1，构建启用 CPU/SSPI as GPIO 并保留 JTAG。检查接线前先断电，背面垫绝缘支撑并固定供电、地线。

### PCM5102 与蓝牙：J13

| 连接 | J13 | FPGA 球位 |
| --- | --- | --- |
| PCM5102 BCK | 37 | D19 |
| PCM5102 LCK / LRCK | 38 | E19 |
| PCM5102 DIN | 39 | C19 |
| PCM5102 SCK / MCLK | 40 | C18 |
| 蓝牙 RX ← FPGA TX | 1 | E14 |
| 蓝牙 TX → FPGA RX | 3 | C15 |

J13-11 为5 V，J13-12 为 GND；蓝牙模块使用3.3 V。PCM5102 模块供电与 SCK 焊桥见[联调说明](docs/pcm5102-bringup.md)。当前名义音频采样率为 **52.5 MHz / 1024 ≈ 51.27 kHz**，不是标准48 kHz。

## 当前采集与状态灯

三路扫描器一直独立运行，不等待 HDMI、串口或 IRQ。当前v5通过顶层参数设为200 kHz，采集策略沿用v4：每路逐颗快速读取 `0x00…0x1B` 的28字节（状态、OOR、12路连续测量值）；周期性读取42字节和 ECR，刷新基线缓存。初始化、持续故障恢复和缓存过期时先完整读取；全零测量值也立即检查 ECR。校验后计算 `max((baseline << 2) - filtered, 0)`，限幅到0～255并逐芯片提交。快速帧的基线来自较早的完整采样，维护读取会使部分轮询更长，详见 v4 说明。HDMI 每帧取整板快照，显示时再乘两倍增益，原始数据不变。

| 上方小灯 | 含义 |
| --- | --- |
| 绿 | 有效数据与运行配置检查成功 |
| 黄橙 | 初始化或短暂读错重试，可能保留最后有效数据 |
| 红 | 持续通信或数据读回异常 |
| 白 | ECR 运行配置异常，需排查复位、供电或写入问题 |
| 亮粉紫 | 独立复核后仍读到 OVCF，需检查 REXT、供电和总线 |

九灯每三颗对应一条总线，每组按地址 0x5A、0x5B、0x5C 排列，不直接等同 PCB 丝印 U1…U9。电极亮红表示感应差值大，成组暗红表示芯片数据无效，电极紫色表示感应超量程。

前两次连续读错先重读，第三次持续失败才清除该芯片数据、报错并延后100 ms重试；通信恢复不做无必要的基线重新校准。配置丢失或确认 OVCF 时重新初始化，其他芯片及总线继续工作。

## 构建与仿真

在工程根目录运行。工具：**Gowin V1.9.12.03**；器件：**GW5AST-LV138PG484AC1/I0**。

```powershell
& 'C:\Gowin\Gowin_V1.9.12.03_x64\IDE\bin\gw_sh.exe' build_touch_hdmi.tcl
```

输出 `impl/pnr/synth21_touch_hdmi_v5_200k.fs`。`build.tcl` 和 IDE 工程 `fpga_project1.gprj` 也统一输出该名称，保留v4/v3对照文件。修改电极几何后先运行 `python tools/gen_touch_hdmi_map.py`；它依赖 Pillow，从 `web/board-layout.js` 生成地图 ROM，当前 ROM 已提交。

仿真依赖 Python/Pillow、Icarus Verilog 和 Gowin 官方 GW5A 模型。下面的安装路径按实际位置替换：

```powershell
powershell -ExecutionPolicy Bypass -File sim/run_touch_hdmi.ps1 `
  -Icarus 'C:\iverilog\bin' `
  -Gowin 'C:\Gowin\Gowin_V1.9.12.03_x64\IDE' `
  -TouchBusHz 200000
```

主脚本运行9项检查：I²C恢复、九芯片扫描、快速读取/缓存、实际时钟下的扫描间隔对比、1008位跨时钟快照、104电极映射、TMDS串行对齐、顶层音频保留、完整720p画面。历史v3另验证过3项旧触摸模块兼容检查；见[v3验证摘要](docs/validation/touch-hdmi-v3.json)。v4记录见[快速读取说明](docs/touch-hdmi-v4-100k.md)，当前测试速率与结果见[v5提频说明](docs/touch-hdmi-v5-200k.md)。完整画面仿真耗时数分钟。

下图使用人工测试数据，**不是实机照片**：

![v3 HDMI 仿真](docs/images/touch-hdmi-v3-simulation.png)

## 已知问题与下一步

- **持续观察触摸稳定性。** 用户已反馈v3手掌覆盖全绿、无错误，v4正常、灯全绿、回落正常，v5本轮“没有问题”；此前掉线的硬件根因仍未定位，尚无长期和全部工况的验证结论。
- **尚未全时序收敛。** v5 于2026-10-17 20:13完成构建，普通数据 setup 最差 +0.386 ns、hold +0.181 ns，最小脉宽通过；仍有3个 HDMI 串行器 RESET recovery 违规，最差 −2.820 ns，与v4相同，以及输入时钟 PR1014 通用布线告警。数据路径通过不等于全部时序通过，详见[v5验证摘要](docs/validation/touch-hdmi-v5-200k.json)。
- **演奏延迟未验证。** v5在52.5 MHz时钟配置的仿真中，保持快速读取策略，100→200 kHz使同一芯片平均更新间隔由10.16 ms缩到4.96 ms，本次正常测量窗口最大5.23 ms；维护、缓存过期和故障处理还会增加间隔。这不是触摸到音频输出的实测值，不能作为整机 ≤10 ms 的达标证明。触摸尚未接入音频。
- 当前完成到v5／200 kHz本轮上板验证。下一步是独立音频控制通路，尚未开始实现。滑音和颤音需要连续数据；音频应直接消费采集结果，不等待 HDMI。

## 网页控制台与工程导航

```powershell
cd web
powershell -ExecutionPolicy Bypass -File .\serve.ps1
```

用 Chrome/Edge 打开 `http://localhost:8123/`。网页保留蓝牙/串口控制与诊断，可显示 STM32 的 `T,<seq>,108,...` 触摸文本。**FPGA HDMI 直接采集不经过网页，网页触摸显示仍需对应 STM32 固件。** STM32 工程位于原工作区的仓库目录之外，未包含在此分支。

| 路径 | 内容 |
| --- | --- |
| `src/top.v`、`src/audio_core.v`、`src/synth/` | 顶层、音频生成与合成引擎 |
| `src/touch/mpr121_bus_scan.v`、`src/touch/i2c_reg.v` | 三芯片轮询、I²C时序与恢复 |
| `src/touch/touch_snapshot_cdc.v` | 整板显示快照跨时钟传递 |
| `src/hdmi/touch_heatmap.v`、`src/hdmi/spectrum_scope_hdmi.v` | 热力图与音频活动柱 |
| `constraints/`、`rom/`、`sim/` | 约束、参数/几何数据与仿真 |
| `web/`、`src/uart/` | 网页、蓝牙/串口控制与遥测 |

[蓝牙说明](docs/ble-link.md) · [音色模型](docs/timbre-models.md) · [钢琴参考模型](docs/piano-reference-model.md) · [接入触摸 HDMI 前的 README 历史记录](docs/history/README-before-touch-hdmi.md)
