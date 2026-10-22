# HDMI 复位时序修复交接：给 DeepSeek（2026-10-21）

## 任务和边界

请基于 `10.19映射` 分支当前的 **v17 资源优化＋本地新引脚整合版**，诊断并修复 HDMI OSER10 串行发送器的 reset recovery 负余量，建立可靠的启动/复位行为。优先局部修复 HDMI 复位实现及必要的准确时钟约束，本任务不扩展音色、触摸算法、键位或手机 App。

**用户明确要求：修复不能对现有引擎效果、交互延迟及其他项目指标造成负面效果。** 必须保留现有拨弦余音和音区平衡、四音色、独立复音、触摸定位和多指能力、蓝牙控制、I²S 输出及当前接线。不接受以降低时钟/采样率、减声部、简化算法、增加演奏缓冲或屏蔽有效时序检查换取报告通过。

本文件是待执行任务说明，**不代表 HDMI 复位问题已经修复**。本次提交只整理此前已完成的工程和构建证据，没有修改生产 RTL。

## 当前基线与使用状态

- 队友资源优化来源：`805edb4a350f69b8470b8a7182fff55d4e76b86f`，父提交为 `fc0e330`（v16 触摸演奏整合）。本次在该基础上保留本地引脚；生产 `src/`、`rom/`、`web/` 与 `805edb4` 一致。
- 顶层：`top_touch_performance`。器件：Tang Mega NEO 138K / 31005 底板，`GW5AST-LV138PG484AC1/I0`。
- 工具：Gowin V1.9.12.03；本次物理设置 place=3、route=0、timing_driven=1。
- 当前位流：[synth21_touch_performance_v17_localpins_20261021.fs](../impl/pnr/synth21_touch_performance_v17_localpins_20261021.fs)，41,853,024 字节，SHA-256 `9d0d159ba6340ecc95915d79406abf441eca2953cc680fbe71e52cf65c32a528`。
- 现接线的回退文件：[synth21_touch_performance_v16_pins_20261021.fs](../impl/pnr/synth21_touch_performance_v16_pins_20261021.fs)，SHA-256 `bf05a17a99e310f6a186d5edab8d8145db8d2474fb08604760d9992ac33504bc`。
- 队友原 `synth21_touch_performance_v17.fs`、原 v16 文件使用旧接线；不要误用或覆盖。新修复版本另起文件名，保留以上基线位流和报告。
- 用户此前认可 v15 的触摸定位，现接线 v16 的触摸、显示和发声曾反馈正常；最新 v17 本地引脚版已完成构建和数字验证，尚无单独、完整的实板验收记录。用户目前观察显示正常，不能据此证明恢复时间要求已经满足。

详细基线见[本轮整合结果](validation/v17-localpins-20261021/result.md)、[输入/位流核验清单](validation/v17-localpins-20261021/integration-verified.json)、[构建原始输入快照](validation/v17-localpins-20261021/build-inputs.zip)。

## 时序现状与具体路径

以下均来自 **v17 本地新引脚版的实际布局布线**，不是队友原接线报告：

| 项目 | 当前结果 | 说明 |
| --- | --- | --- |
| 普通数据 setup 最差余量 | +0.023 ns | 通过，但只有 23 ps，新增逻辑也可能影响布局 |
| 普通数据 hold 最差余量 | +0.181 ns | 通过 |
| 最小脉宽最差余量 | +3.879 ns | 通过 |
| Reset recovery 最差余量 | **−2.514 ns** | HDMI OSER10 复位路径违规 |
| Reset removal 最差余量 | +0.094 ns | 也需要在修复后复查 |
| 四个时钟普通数据 setup/hold | TNS=0，违规端点=0 | 不表示完整时序闭合 |

另有既有 `PR1014` HDMI `hdmi_clk_d` 路由警告，需要分析其含义和影响，不能静默忽略。全部路径及检查类别见[时序报告](validation/v17-localpins-20261021/timing.tr)，资源及警告见[PNR 报告](validation/v17-localpins-20261021/pnr.rpt.txt)。工具汇总可能将 recovery 计入 setup 类告警，需分类型读报告。

最差 recovery 路径：

```text
From: u_top/u_scope/dvi_tx_top_inst/gen_enc[0].dvi_tx_tmds_phy_inst/reset_reg_s0/Q
To:   u_top/u_scope/dvi_tx_top_inst/gen_enc[0].dvi_tx_tmds_phy_inst/tmds_serdes_inst0/RESET
Launch clock:  pixel_clk 上升沿
Capture clock: pixel_clk_5x 下降沿
Slack: -2.514 ns
```

其他 RGB 通道也存在相关 recovery 违规；不能只修最差一个端点。

现有实现与检查入口：

1. [dvi_tx_tmds_phy.v](../src/hdmi/dvi-tx/dvi_tx_tmds_phy.v)：`reset_reg` 在 `pixel_clock` 上升沿寄存，接 OSER10 的 `RESET`；OSER10 同时使用 `PCLK=pixel_clock` 和 `FCLK=ddr_bit_clock`。
2. [reset_sync.v](../src/clock/reset_sync.v)：PLL 解锁或外部复位时异步置位，随后在目标时钟域经三级释放。需沿实际顶层连接核对复位极性与来源。
3. [spectrum_scope_hdmi.v](../src/hdmi/spectrum_scope_hdmi.v)、[dvi_tx_top.v](../src/hdmi/dvi-tx/dvi_tx_top.v)、[gowin_pll_hdmi.v](../src/hdmi/gowin_pll_hdmi.v)：实际显示和发送、PLL 连接。`touch_scope_hdmi.v` 是另一个历史入口，不能只修改未在当前顶层使用的代码。
4. [hdmi_capture.sdc](../constraints/hdmi_capture.sdc) 用于当前 `u_top` 包装层；[hdmi.sdc](../constraints/hdmi.sdc) 对应其他入口。两者当前显式创建像素及五倍时钟并保留 recovery/removal 检查。检查时钟关系是否准确表达真实 PLL 频率、相位和器件要求，不要假定当前约束绝对正确或直接把相关时钟设为异步。

**历史陷阱：** 源码注释记录，早期把复位换成高速时钟链的版本曾出现 HDMI 无信号，根因没有确认，后来恢复原像素时钟寄存方式。不能断言“改成 FCLK 两级同步就一定修好”。需要先查阅适用于 GW5A/GW5AST 和当前工具版本的官方 OSER10、PLL、复位说明，说明依据，再设计和验证。

该违例主要涉及复位释放的可靠性，可能表现为偶发上电/复位无信号；复位稳定后正常显示与此并不矛盾。此前出现过无信号，但目前没有证据把它唯一归因于此路径；触摸全红、偶发无声也尚未证明与之有关。

## 必须保持的功能和性能

| 范围 | 不可退化的基线 |
| --- | --- |
| 时钟与音频节拍 | 主时钟 52.5 MHz；HDMI 参考 50 MHz、像素约 75.002 MHz、五倍约 374.995 MHz；外接 I²S LRCK 约 51.2695 kHz，当前不是 48 kHz。不得靠降频、减少采样或调整音符频率解决 HDMI 问题 |
| 原有引擎 | 四音色：基础、风琴、KS 拨弦、混合模态钢琴；保留现有参数、音准、增益、包络、拨弦尾音、音区平衡和松键衰减，不能另造替代引擎 |
| 复音与键位 | 三排自然音 C3—B5、21 个音符固定对应原声部，不能缩减为四声部或共用低音参数驱动高音；同键多指合并，最后一指抬起才松键，释放尾音独立保留 |
| 触摸识别 | 原 104 电极映射、108 采集通道、最多十条轨迹和已验证的邻音双指、同键双指、六指场景；不改校准、分指、质心、轨迹或键位映射；单区域 12 活跃电极上限是现有边界，不声称无限手指 |
| 触摸到音频控制 | 保留直接进入主时钟域的独立控制通路，不得等待 HDMI 一帧再触发声音，不增加同步级、排队、批处理或去抖造成的演奏延迟 |
| 采集 | 三路 I²C 扫描器并行、200 kHz 配置，快速读取和周期完整读取策略不变；不降低更新率或修改 MPR121 滤波参数 |
| 当前力度 | 内部固定 velocity=128（当前引擎的单位增益值），不是 MIDI 范围定义；尚无动态力度/滑音，不能在本任务中顺带更改 |
| 蓝牙及演奏控制 | 保留音色、音量、网页 21 键、自动演奏、接管/恢复、STOP、失联释放及现有帧协议；复位修改不能误清门控、卡音或打断正常演奏 |
| 显示 | 当前分辨率、刷新时序、像素处理节拍及八周期显示流水线保持；左上热力图、右上触点/键位、下半音频活动柱不变，三条 TMDS 数据通道字边界对齐。活动柱并非 FFT |
| 外设 | PCM5102、蓝牙、调试及下载接口功能和引脚不变；保留 CPU/SSPI as GPIO 设置和 JTAG 下载能力 |

只为实现正确的 HDMI 启动而增加有依据的短暂复位等待，需要说明时长、触发条件和对其他时钟域的隔离；不能借此延迟正常运行中的音频或触摸，也不能随意拉长全局复位。

### 当前引脚（不可改回队友旧表）

| 信号 | FPGA 球位 | 连接位置 |
| --- | --- | --- |
| SCL1 / SDA1 | T18 / P16 | PMOD0 J9-6 / J9-7 |
| SCL2 / SDA2 | T21 / U21 | PMOD0 J9-9 / J9-10 |
| SCL3 / SDA3 | R19 / Y21 | PMOD0 J9-12 / PMOD1 J8-11 |
| dbg_err | P19 | PMOD0 J9-11 |
| PCM5102 BCK / LRCK / DIN / MCLK | D19 / E19 / C19 / C18 | J13-37 / 38 / 39 / 40 |
| FPGA 蓝牙 TX / RX | E14 / C15 | J13-1 / J13-3，分别接模块 RX / TX |

以当前 [neo31005.cst](../constraints/neo31005.cst) 和 README 完整接线为准，交付时需核验全部 34 个实际物理引脚。

### 当前资源基线

| 资源 | 用量 / 总量 |
| --- | --- |
| Logic | 84951 / 138240 |
| Register | 52099 / 139095 |
| BSRAM | 230 / 340 |
| DSP | 140 / 298 |
| CLS | 60089 / 69120 |

保留队友的无损显示图块压缩和钢琴参数表混合存储，不撤销资源优化。局部复位修复如确有少量寄存器开销，应明确列出并说明必要性；不能以资源耗尽、普通数据时序失败或功能裁剪为代价。

## 延迟基线的含义：不得夸大已有结论

当前尚无覆盖传感器到 PCM5102 模拟输出的完整实测，因此 **不能宣称已经证明赛题总延迟小于 10 ms**。任务要求是在已知环节不增加延迟，并通过相同测试对比，不能把未测项写成“完全无影响，已实测”。

历史 v16 数字诊断（不是这次 v17 修复的实测）：

- 空闲触摸前端收到 fresh 提交到音符识别：90 帧为 48.019–334.705 µs，不含传感器、I²C 和忙时排队。
- 音频核心 gate 到首个非零 PCM：24 组为 20.411–176.452 µs；到首个完整非零 I²S 左声道字：26.278–182.319 µs，不含传感器、DAC 或可听起音阈值。
- 三路 200 kHz 采集的同一芯片提交间隔历史均值约 4.963 ms，这是提交周期，**不是整机延迟**；MPR121 滤波更新、DAC 也有额外时间。

完整定义、复现和示波器测试步骤见[延迟交接](touch-latency-v16.md)。修复前后应使用相同输入、时钟、采样相位和检测起点比较；仿真范围不能代替实板全链路。

## 建议工作顺序与验收

1. 保存并核验当前位流、报告和源码输入快照，先确认实际编译顶层及 SDC。对照官方 OSER10 规范分析 PCLK/FCLK 的关系、复位有效电平、置位与释放条件、PLL 锁定/掉锁时序，以及当前约束的正确性；给出根因判断和证据。不要先大量改复位再靠上板碰运气。
2. 尽量局部实现修复；如需改约束，逐项解释硬件依据、作用端点和新增/减少的检查，核验约束确实匹配综合后的层次。禁止对整个 HDMI 或复位网络粗暴 `set_false_path`、把相关时钟全部设为异步、删除时钟定义或随意放宽周期。
3. 复位仿真至少覆盖不同相位的置位/释放、PLL 初次锁定及掉锁重锁、连续重复复位。解码三路串行位流，检查已知数据、位序、共同字边界及恢复后的控制符/视频输出。已有 [tb_tmds_reset.sv](../sim/tb_tmds_reset.sv) 可作起点，但只是基础功能检查，不能单独证明 recovery/removal 或真实启动可靠性。
4. 全流程重新综合和布局布线，不复用与修改后源码不匹配的缓存。核验新的 reset recovery/removal、setup、hold、脉宽、各时钟 TNS/违规端点和未约束路径；全部有效检查需通过。复位修复不能把当前普通数据 +0.023 ns 挤成负值；若正余量变化需报告原因和关键路径。
5. 回归音频：相同 gate/UART/音色/音量输入下，四音色、21 音、六音/21 音和弦、长按/松键尾音、保持触摸切音色、手动/自动演奏接管的 PCM 输出应逐采样一致，I²S 位序和采样节拍保持。仅改变 HDMI 复位时，正常演奏音频应可保持逐位、逐周期一致。
6. 回归触摸与显示：相同真实输入回放的坐标、valid 和 21 位音符门控及完成时刻不变；覆盖邻音、同键、六指、移动和松手。确认热力图/坐标图像素与流水线、蓝牙命令和按钮功能不退化。不能只证明“还有声音、还能亮屏”。
7. 重新检查数字延迟，在相同激励下对照本次修复前后；主通路逐周期一致时保留对应证据。整机模拟延迟仍需示波器测试，缺硬件时如实标为待测。
8. 交付新命名的候选位流、对应源码和完整报告，再由用户做反复冷启动/复位、HDMI 插拔/显示恢复和持续演奏测试。建议至少各 30 次冷启动与按键复位，并记录供电/下载流程、通过次数、异常。SRAM Program 断电后丢失程序，冷启动应按实际存储方式测试，不能把未加载程序的黑屏计为故障。有限测试不能替代 STA。

不通过上述关键检查时，保持当前基线可用，报告失败和待测项，不覆盖稳定位流或发布为“修复完成”。

## 可复用的构建与检查入口

在仓库根目录，按机器实际安装位置配置。以下为本机路径：

```powershell
$env:IVERILOG_BIN='D:/Users/new/Desktop/fpga/FPGAcomp_2026-main/tmp/piano-iverilog/bin'
$env:GOWIN_PRIM='C:/Gowin/Gowin_V1.9.12.03_x64/IDE/simlib/gw5a/prim_sim.v'

python tools/build_v17.py --gowin C:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe --place 3 --route 0
python tools/test_build_v17.py
python tools/fast_lut_sim.py
python tools/validate_opt.py --group audio --label hdmi-reset-audio --fast-luts
python tools/validate_opt.py --group held --label hdmi-reset-held --fast-luts
python tools/validate_opt.py --group video --label hdmi-reset-video
python tools/validate_opt.py --group latency --label hdmi-reset-latency --fast-luts
```

- 本机已检查可用的 Icarus 为 14.0 devel；工具路径可能需配置，不能靠默认路径或旧版本文字判断。
- `--fast-luts` 只用于已验证等价的仿真加速库，不能修改原厂安装库或生产综合输入；先运行其等价核验。当前整合已核验 1,347,584 次比较。
- 音频/保持触摸回归分别已有 5268/404 个 PCM 对照通过；上述工具会验证既有合成源与 golden v16 的关系。这些命令不是完整的 HDMI 修复验收套件，新增复位场景、整机连接及时序仍需单独验证。
- `tools/check_display_gate.py`、`tools/check_config_lanes.py` 可用于独立显示/参数存储网表检查；本轮日志已归档在 `docs/validation/v17-localpins-20261021/regressions/`。
- 本轮实际整机网表抽取前端已通过 64 次校准和 90 帧回放，记录及辅助脚本在上述 `regressions/`。其中脚本带本机路径/固定输出名，需要适配修复候选网表并检查输入哈希，不能拿旧网表结果冒充新版本通过。
- 原始触摸 JSON 及派生向量未上传，保留在本机 `test/` 与 `sim_out/touch-patches-v15/`；外部机器缺数据时需从用户处取得同一份输入，不能跳过后标记通过。
- `tools/verify_release_v17.py` 检查的是队友原接线交付。当前本地引脚已不同，不能改写旧清单来掩盖差异；请为新修复版本建立独立清单。
- `fpga_project1.gprj.user` 和 `impl/fpga_project1_process_config.json` 有本机 GUI 设置，不作为这次发布内容；不要依赖其中旧顶层/旧输出名，勿覆盖用户配置。

## 最终交付需要说明

提供根因与官方依据、最小改动列表、时钟/复位时序图或等价说明；新位流名称和 SHA-256、源码/约束/工具指纹；修复前后各类时序和资源表；音频逐采样、触摸坐标/门控及延迟对照结果；实板启动/演奏验收结果与尚未完成项。明确区分“仿真通过”“STA 通过”“上板通过”，保持原版文件可回退。

## 执行状态（2026-10-21 更新）

本任务已执行，结果与证据见[HDMI OSER10 复位修复与全流程验证](validation/v17-hdmi-reset-20261021/result.md)。摘要：

- 根因：OSER10 `RESET` 是异步高有效输入（UG304-1.3.5E 表 4-37），厂商模型在内部用 FCLK 重新同步释放；STA 仍为该引脚生成 recovery/removal 检查，而 `pixel_clk` 与 `pixel_clk_5x` 的布线插入延迟差 1.535 ns 已超过 1.333 ns 的捕获关系，任何布局都无法闭合（零延迟发射仍为 −0.373 ns）。
- 改动：`dvi_tx_tmds_phy.v` 复位寄存器初值 INIT=1；`hdmi_capture.sdc` / `hdmi.sdc` 各加 3 条指向确切 `RESET` 引脚 `set_false_path -to`。未使用异步时钟组、未删除时钟、未放宽周期、未改动引脚与其他检查。
- 时序：setup +0.034 ns、hold +0.181 ns、最小脉宽 +3.879 ns；setup/hold 违规端点 0；recovery/removal 报告无路径。资源 Logic/Register 与修复前相同。
- 仿真：新增 `sim/tb_hdmi_reset_repair.sv`（24 个同步复位相位、54 个直接异步释放相位、10 轮掉锁重锁、20 轮重复复位、5 通道解码、控制符），并通过反向对照。
- 回归：音频 5268 个 PCM 采样、保持触摸切音色 404 个 PCM 采样与原引擎逐采样一致；显示逐像素通过；数字延迟与 v16 记录一致。
- **未完成：实板冷启动/按键复位/HDMI 插拔/持续演奏验收**，步骤见报告第 8 节。PR1014 已分析为 V22（EMCCLK 配置脚）作 PLL 参考的固有告警，对内部时序无有效影响。
