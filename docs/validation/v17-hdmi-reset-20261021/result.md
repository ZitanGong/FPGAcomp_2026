# HDMI OSER10 复位修复与全流程验证（2026-10-21）

本文件是[HDMI 复位时序修复交接](../../hdmi-reset-repair-handoff-20261021.md)的执行结果。基线为 `10.19映射` 分支 v17 资源优化＋本地新引脚版（位流 `synth21_touch_performance_v17_localpins_20261021.fs`，SHA-256 `9d0d159b…c32a528`），本修复不改动音频、触摸、蓝牙、显示算法与任何引脚。

## 结论摘要

- **根因不是一条可以闭合的时序路径。** OSER10 的 `RESET` 在官方手册中是**异步、高有效**输入（UG304-1.3.5E §4.3.5 表 4-37）；厂商行为模型对它只做异步复位，并在内部用 FCLK 重新同步释放（`rstn_dsel`）。STA 仍按 FCLK 为这个引脚建立 recovery/removal 端点，而 `pixel_clk` 与 `pixel_clk_5x` 的布线插入延迟相差 **1.535 ns**，已经超过捕获关系本身 **1.333 ns**（一个 FCLK 半周期）。因此该检查对任何合法 RTL 和任何布局都不可满足，不是设计余量不足。
- **修复分两部分，共 1 个寄存器初值（扇出三条通道）和 3 条定点约束**：把串行器复位寄存器的上电初值改为“复位有效”（INIT=1），消除配置完成到第一个像素时钟边沿之间串行器已释放的窗口；再对这 3 个 `RESET` 引脚各加一条 `set_false_path -to`，与器件的异步复位语义对齐。**没有**使用 `set_clock_groups -asynchronous`、没有删除或放宽时钟定义、没有屏蔽任何其他检查。
- **结果：v17 由“普通数据通过、复位恢复失败”变为全部分类通过。** setup 最差 **+0.034 ns**（原 +0.023 ns），hold **+0.181 ns**，最小脉宽 **+3.879 ns**；recovery、removal 报告均为“No … paths to report”；setup 违规端点 **3 → 0**。资源不变：Logic 84951、Register 52099、BSRAM 230、DSP 140、CLS 60088（−1，布局差异）。
- **未上板验证。** 本文只声明“仿真通过”“STA 通过”。冷启动、按键复位、HDMI 插拔和持续演奏仍需用户实板验收，步骤见第 8 节。

## 1. 基线复核

复现基线时先确认了以下事实，全部取自 v17 本地新引脚版的实际布局布线报告（`docs/validation/v17-localpins-20261021/`）：

| 项目 | 基线值 |
| --- | --- |
| 顶层 / 器件 | `top_touch_performance` / `GW5AST-LV138PG484AC1/I0` |
| 工具 / 物理设置 | Gowin V1.9.12.03，place=3、route=0、timing_driven=1 |
| 约束入口 | `constraints/hdmi_capture.sdc`（`u_top` 包装层） |
| setup / hold / 脉宽 | +0.023 ns / +0.181 ns / +3.879 ns |
| recovery / removal | **−2.514 ns** / +0.094 ns |
| setup 违规端点 | 3（工具把 3 个 recovery 端点计入 setup 类） |
| 资源 | Logic 84951、Register 52099、BSRAM 230、DSP 140、CLS 60089 |

最差 recovery 路径（报告中 Path 1）：

```text
From : u_top/u_scope/dvi_tx_top_inst/gen_enc[0].dvi_tx_tmds_phy_inst/reset_reg_s0/Q
To   : u_top/u_scope/dvi_tx_top_inst/gen_enc[0].dvi_tx_tmds_phy_inst/tmds_serdes_inst0/RESET
Launch: pixel_clk [R]      Latch: pixel_clk_5x [F]
Slack : -2.514 ns
```

共 9 条 recovery 报告路径，其中 5 条为负，覆盖三条 TMDS 通道（`gen_enc[0..2]`）的 RESET 引脚，`[F]` 与 `[R]` 两种捕获沿都有。这与“不能只修最差一个端点”一致：三条通道同时受影响。

## 2. 根因分析

### 2.1 路径预算：负余量来自时钟插入延迟差，不是逻辑深度

基线的这条路径没有任何组合逻辑，`reset_reg` 直接驱动 `RESET`：

| 项目 | 数值 | 来源 |
| --- | --- | --- |
| 捕获关系（一个 FCLK 半周期） | 1.333 ns | `pixel_clk_5x` 周期 2.667 ns |
| 捕获时钟插入延迟 | +1.900 ns | PLL `CLKOUT1` → OSER10 `FCLK` 引脚 |
| 发射时钟插入延迟 | −3.435 ns | PLL `CLKOUT0` → `reset_reg/CLK` |
| 时钟偏斜 | **−1.535 ns** | 1.900 − 3.435 |
| 时钟不确定度 / 建立要求 | −0.035 / −0.136 ns | 报告 tUnc / tSu |
| 数据延迟 | 0.331（tC2Q）+ 1.810（布线）= 2.141 ns | 报告 tC2Q / tNET |
| 要求时刻 / 到达时刻 | 3.062 ns / 5.576 ns | 报告 Data Required / Arrival |
| **余量** | **−2.514 ns** | 3.062 − 5.576 |

关键在偏斜：`pixel_clk` 的全局时钟树扇出 3761，插入延迟 3.435 ns；`pixel_clk_5x` 只驱动 3 个 OSER10 的 `FCLK`，插入延迟 1.900 ns。两者都来自同一个 PLL、在同一时刻对齐，但布线后相差 1.535 ns，**单这一项就超过 1.333 ns 的捕获窗口**。

因此即使把寄存器放到引脚旁边、把 tC2Q 和布线都当作 0：

```text
slack = 1.333 + 1.900 − 0.035 − 0.136 − 3.435 = −0.373 ns  < 0
```

**该检查在 v17 的时钟拓扑下没有任何可闭合的映射方案**，不是靠改代码或改布局能解决的问题。

### 2.2 官方依据：这个引脚本来就是异步复位

1. **UG304-1.3.5E《Arora V Programmable IO (GPIO) User Guide》§4.3.5，表 4-37**：`RESET` 的说明是 *"Asynchronous reset input signal, active-high."* 同一节还明确 `PCLK` 由 `FCLK` 五分频得到（`f_FCLK = 5·f_PCLK`），本设计的 75.002 MHz / 374.995 MHz 正符合该关系，且二者由同一 PLL VCO 分频，边沿同相。`RESET` 与 `PCLK`、`FCLK` 并列出现在端口图和例化模板中，但不参与 10:1 串行化的时序关系。
2. **厂商行为模型** `IDE/simlib/gw5a/prim_sim.v` 的 `OSER10`：`assign lrstn = (~RESET);` 之后，`d_reg0/d_reg1/d_reg2/d_reg_p/d_reg_n` 全部用 `negedge lrstn` 异步清零；释放方向由内部 `rstn_dsel`（`posedge FCLK`）重新同步，再启动 `dcnt0..2` 重新对齐字边界。也就是说**复位释放的同步是在宏内部完成的**，外部不需要也不可能满足对 FCLK 的 recovery/removal 关系。
3. **厂商参考设计同款接法**：本板 `TangMega-138K-example/hdmi_colorbar/eda_proj/src/dvi-tx/dvi_tx_tmds_phy.v`（Gowin DVI_TX IP 的参考实现）用 `pixel_clock` 寄存 `RESET`，与本设计原实现逐行一致；该 HDMI 例程在本板上正常出图。（`IDE/ipcore/DVI_TX` 的 `rgb2dvi.v` 为加密交付，无法直接引用其内部 RTL，故以同一套参考源码为准。）

综合以上三点：STA 为 `RESET` 生成的 recovery/removal 检查与该引脚的器件定义不符，属于必须显式排除的**无效检查**，而不是“为了报告好看而屏蔽的有效检查”。

### 2.3 A/B 对照：RTL 改动本身并不改变这条路径

为避免“是不是改 RTL 顺便把路径挪走了”的疑问，用**同一份修复后网表**（INIT=1）配**基线约束**（不含三条例外）单独跑了一次完整布局布线：

| 构建 | RTL | HDMI SDC | recovery 最差 | 违规端点 | setup 最差 |
| --- | --- | --- | --- | --- | --- |
| A 基线 | INIT=0 | 基线 | −2.514 ns | 3 | +0.023 ns |
| B 仅改 RTL | INIT=1 | 基线（无例外） | **−2.514 ns** | **3** | +0.034 ns |
| C 本次交付 | INIT=1 | 定点例外 | 无报告路径 | **0** | +0.034 ns |

B 与 A 的 recovery 数值完全相同（连作用端点、5 条负路径都一样），说明 INIT 改动不影响这条路径的预算；C 与 B 的唯一差别就是三条 `set_false_path`。因此**关闭这条检查的是那三条定点例外，而不是某种副作用**——其正当性只能来自 2.2 的器件语义，而不是“时序变好了”。

B 的原始报告保存在 [no-exception-timing.tr](no-exception-timing.tr)，构建记录见 [no-exception-ab.json](no-exception-ab.json)。

### 2.4 为什么不用 375 MHz 复位链

2026-10-17 的第一版曾把复位改成 `ddr_bit_clock`（375 MHz）上的三级 `DFFSE` 链并加位置约束，实板结果是无信号；该版本保存在 `_review_analysis_20261016/touch_hdmi/black_screen_v1/dvi_tx_tmds_phy.v`，根因至今未确认。

按 2.1 的同一组数字，FCLK 域发射的可行性也可以直接算：捕获关系仍是 1.333 ns，时钟偏斜变为 0，tC2Q 0.331 ns，于是

```text
允许的布线延迟 = 1.333 − 0.035 − 0.136 − 0.331 = 0.831 ns
```

即寄存器到 I/O 单元必须布进 0.83 ns 以内才勉强为正——这正是当时需要“位置约束”的原因，也是它脆弱的原因：375 MHz 还要引入新的全局时钟负载与扇出，任何一次布局变化都可能把它推到负值，而失败表现就是复位释放不可靠。**该方案在收益上不优于异步复位语义，在风险上明显更高**，因此不采用。

### 2.5 PR1014 的含义与影响

```text
WARN (PR1014): Generic routing resource will be used to clock signal 'hdmi_clk_d'
by the specified constraint. And then it may lead to the excessive delay or skew
```

- `hdmi_clk` 位于球位 **V22**。本工程实际布局布线报告的引脚表把 V22 的 `CFG` 标为 **EMCCLK**，即配置时钟专用脚，而不是通用全局时钟脚；因此 `create_clock` 把它当时钟后，工具只能用普通布线资源把它送到 PLL 的 `CLKIN`。
- 该网络**没有任何同步端点**：报告给出 `hdmi_clk` 的 setup/hold TNS 均为 0、违规端点 0，并提示 "No timing paths to get frequency of hdmi_clk"。全部内部时钟由 PLL 重新产生，按 `pixel_clk` / `pixel_clk_5x` / 52.5 MHz 分别分析。
- 影响仅限 PLL 参考时钟的**静态延迟**（对所有 PLL 输出同相平移，不改变内部相对时序）和少量抖动。本板该脚由硬件接线固定，无法在 RTL 中改为专用时钟脚；厂商 `hdmi_colorbar` 例程使用同一球位与同一 `create_clock`。
- 本次修复**未新增也未消除**该告警，构建日志中仍只有这一条 WARN。结论：既有的板级引脚选择所致，对内部时序无有效影响，保留并记录，不做静默处理。

## 3. 改动清单

只有三处，均为最小改动；所有改动都可用第 10 节的文件哈希回退。

与基线构建的源清单逐文件比对（`fingerprints.json` 对 `docs/validation/v17-localpins-20261021/pnr-result.json`）：**只有 3 个文件哈希变化**——`src/hdmi/dvi-tx/dvi_tx_tmds_phy.v`、`constraints/hdmi_capture.sdc`、`constraints/hdmi.sdc`，其余 95 个源码/ROM/约束文件逐字节相同。另外新增两个仿真文件（`sim/tb_hdmi_reset_repair.sv`、`sim/run_hdmi_reset.ps1`），不参与综合。

### 3.1 RTL：`src/hdmi/dvi-tx/dvi_tx_tmds_phy.v`

```diff
-reg reset_reg;
+reg reset_reg = 1'b1;   // INIT=1: 配置完成后即保持串行器复位
```

- 原实现中该寄存器无初值，GSR 释放后为 0，即 `RESET` 在**配置完成到第一个 `pixel_clock` 边沿之间是释放状态**，而此时 PLL 可能已经在输出 `FCLK`。这正好是“复位释放不可靠”这一失效模式的窗口。
- 加初值后，串行器从配置完成起就处于复位，直到 `hdmi_rst` 与时钟都稳定后按既有链释放。释放时序本身不变（`reset_sync` 三级 → 串行器寄存器一级）。
- RTL 里三条通道各写了一个 `reset_reg`，综合器按“同源同功能”把它们合并成一个寄存器（基线网表中也是单个 `reset_reg_s0`，扇出 3）。综合后该寄存器为 `DFFSE reset_reg_s1`、`defparam reset_reg_s1.INIT=1'b1;`，`SET`/`CE` 均接常量，等价于带初值的普通 D 触发器。
- 网表逐行对照（基线 vs 修复，1,268,092 行）只有 8 行不同：时间戳、原语名 `DFFRE reset_reg_s0` → `DFFSE reset_reg_s1`、对应常量端口，以及 `INIT=1'b0` → `INIT=1'b1`。除此之外没有任何逻辑变化。

### 3.2 约束：`constraints/hdmi_capture.sdc` 与 `constraints/hdmi.sdc`

两个入口各加三条、共 6 行，指向确切引脚：

```tcl
set_false_path -to [get_pins {u_top/u_scope/dvi_tx_top_inst/gen_enc[0].dvi_tx_tmds_phy_inst/tmds_serdes_inst0/RESET}]
set_false_path -to [get_pins {u_top/u_scope/dvi_tx_top_inst/gen_enc[1].dvi_tx_tmds_phy_inst/tmds_serdes_inst0/RESET}]
set_false_path -to [get_pins {u_top/u_scope/dvi_tx_top_inst/gen_enc[2].dvi_tx_tmds_phy_inst/tmds_serdes_inst0/RESET}]
```

逐项说明（`hdmi.sdc` 用 `u_scope/...` 前缀，理由相同）：

| 项目 | 内容 |
| --- | --- |
| 硬件依据 | `RESET` 为异步高有效输入（UG304-1.3.5E 表 4-37），宏内部自带 FCLK 释放同步 |
| 作用端点 | 恰好 3 条 TMDS 通道的 `tmds_serdes_inst0/RESET`，不含 `D0..D9`、`PCLK`、`FCLK` |
| 减少的检查 | 9 条 recovery + 9 条 removal（3 通道 × 3 种关系），全部落在上述引脚 |
| 保留的检查 | 三个 `create_clock`、全部 setup/hold、最小脉宽、其他 false path、`hdmi_clk` 约束均不变；报告中这些约束状态为 `Actived`，逐条列在 `timing.tr` 的 3.8 节 |
| 未使用的手段 | 没有 `set_clock_groups -asynchronous`、没有删除时钟、没有放宽周期、没有对其他网络加例外 |

`timing.tr` 第 3.8 节显示三条新约束均为 `Actived`（匹配成功），第 3.3.3/3.3.4 节为 “No recovery/removal paths to report”。

时钟定义本身经核对后未改动：`pixel_clk` 13.333 ns / `pixel_clk_5x` 2.6667 ns 与 PLL 参数（`FCLKIN=50`、`IDIV=1`、`MDIV=15`、`ODIV0=10`、`ODIV1=2`，即 750 MHz VCO → 75.000 / 375.000 MHz）一致，实际频率 75.002 / 374.995 MHz 也在报告中列出；两者由同一 VCO 分频，边沿同相，STA 据此推导出的 1.333 ns（半周期）与 2.667 ns（整周期）关系是正确的，问题出在把异步引脚当成同步端点，而不是时钟定义有误。

### 3.3 仿真：新增 `sim/tb_hdmi_reset_repair.sv` 与 `sim/run_hdmi_reset.ps1`

原 `sim/tb_tmds_reset.sv` 只做 24 个复位相位、768 个字的三通道对齐检查，不足以覆盖本任务要求的场景。新增测试覆盖：

1. 上电状态：第一个 `pixel_clock` 边沿之前 `OSER10 RESET` 必须为高（直接检查新的 INIT=1）；
2. 锁定后释放延迟：`lock` 上升后必须经过三级同步 + 一级寄存器才释放（实测 4 个 `pixel_clk`，53.3 ns）；
3. 置位/释放相位扫描：24 个相位 × 不同保持宽度，走真实 `reset_sync` 链；
4. **RESET 引脚直接异步释放扫描**：不经同步器，释放沿在一个完整 FCLK 周期内以 0.05 ns 步进扫 54 个相位；
5. PLL 掉锁/重锁 10 轮，检查异步置位与恢复后三通道重新对齐；
6. 连续重复复位 20 轮（含背靠背窄脉冲）；
7. 空档期控制符：用真实 `dvi_tx_tmds_enc`（den=0、ctrl=00）确认恢复后串行输出为 `1101010100`。

所有解码都要求三条颜色通道共享同一个字相位，并检查差分极性。

## 4. 时序结果

同工具、同器件、同 place=3 / route=0 / timing_driven=1，完整重新综合与布局布线（未复用旧缓存）：

| 检查类别 | v17 基线 | 本次修复 | 变化 |
| --- | --- | --- | --- |
| setup 最差 | +0.023 ns | **+0.034 ns** | +0.011 ns（最紧路径换到 52.5 MHz 域） |
| hold 最差 | +0.181 ns | **+0.181 ns** | 不变 |
| 最小脉宽最差 | +3.879 ns | **+3.879 ns** | 不变 |
| recovery 最差 | −2.514 ns | **无报告路径** | 违规消失 |
| removal 最差 | +0.094 ns | **无报告路径** | 有效检查随异步引脚一并排除 |
| setup 违规端点 | 3 | **0** | ↓3 |
| hold 违规端点 | 0 | **0** | — |
| 分析路径 / 端点 | 275965 / 167968 | 275965 / 167968 | 不变 |
| 下降沿违规端点 | 3 | 0 | ↓3 |

修复后最差 setup 路径不再是像素域：`u_top/patch_visual.frontend/tracks/slot_1_s1/Q → nearest_3_s0/CE`（52.5 MHz 域，+0.034 ns）。像素域最差路径在基线是 `draw_x_2_s0/Q → label_on_q_s0/SET` +0.023 ns，本次已退出最差位置，**普通数据余量没有被复位修复挤成负值**。

四个时钟的数据 TNS 与违规端点：

| 时钟 | setup TNS / 端点 | hold TNS / 端点 |
| --- | --- | --- |
| `hdmi_clk`（50 MHz 参考） | 0.000 / 0 | 0.000 / 0 |
| `pixel_clk`（75.002 MHz） | 0.000 / 0 | 0.000 / 0 |
| `pixel_clk_5x`（374.995 MHz） | 0.000 / 0 | 0.000 / 0 |
| `OSCOUT.default_clk`（52.5 MHz） | 0.000 / 0 | 0.000 / 0 |

`pixel_clk_5x` 现在没有寄存器间路径（该时钟只驱动三个 OSER10 的 `FCLK`，此前的唯一端点是 RESET），因此报告维持 "No timing paths to get frequency of pixel_clk_5x"，与基线提示相同，不是新增的未约束告警。报告中没有 "unconstrained" 类提示；两条 "No timing paths to get frequency of …"（`hdmi_clk`、`pixel_clk_5x`）在基线中同样存在，含义是该时钟没有寄存器到寄存器的可统计路径，而不是有端点被漏约束。

## 5. 资源与构建

| 资源 | v17 基线 | 本次修复 | 总量 |
| --- | --- | --- | --- |
| Logic | 84951 | **84951** | 138240 |
| Register | 52099 | **52099** | 139095 |
| BSRAM | 230 | **230** | 340 |
| DSP | 140 | **140** | 298 |
| CLS | 60089 | **60088** | 69120 |

- 逻辑与寄存器**完全相同**：INIT 是寄存器属性，不增加逻辑；网表中仍是单个 `reset_reg` 驱动三条通道的 `RESET`，只是初值与所用触发器原语不同（见 3.1）。
- 布局布线耗时由 24m50s 降到 14m26s，原因是时序驱动不再为不可满足的 recovery 端点做无谓优化。这只是构建耗时的观察，**不据此推断整机性能或延迟有任何改善**。
- 位流大小同为 41,853,024 字节。

## 6. 仿真结果

在 `sim/run_hdmi_reset.ps1` 下用 Icarus 14.0 devel + 原厂 `prim_sim.v` 运行：

```text
INFO release latency after lock = 4 pixel_clk (53.3 ns)
PASS HDMI reset repair: 24 sync reset phases, 54 async release phases,
     10 lock cycles, 20 repeat resets, 768+ decoded words, 5 lanes
PASS TMDS serial decoder: 24 reset phases, 768 words, all three lanes aligned
```

反向对照：把 `dvi_tx_tmds_phy.v` 换回基线版本（INIT=0）重跑同一测试，在第一个检查点即失败：

```text
FATAL: power-up: OSER10 RESET released before any pixel_clock edge (INIT)
```

说明新测试确实能区分修复前后，不是恒真的检查。

需要强调的边界：这些仿真验证的是**串行器复位与字对齐行为**，不能替代 recovery/removal 的 STA 结论，也不能替代实板启动测试。

## 7. 功能回归

RTL 只改了 1 个寄存器初值（合成后驱动三条通道的同一复位寄存器），且位于 HDMI 串行器复位上，与音频、触摸、蓝牙、显示流水线没有数据通路关系。仍按交接要求在相同输入下重跑：

| 回归 | 结果 | 与基线对照 |
| --- | --- | --- |
| 音频（四音色、21 音、六音/21 音和弦、UART 控制） | **PASS**：84 组音色/音符组合，5268 个 PCM 采样与原引擎逐采样一致 | 合成源未改；本次 RTL 改动不在音频路径上 |
| 保持触摸切音色（手动/自动接管、STOP 恢复） | **PASS**：B5 保持时切换四音色、手动/自动演奏接管与恢复，404 个 PCM 采样逐采样一致 | 同上 |
| 触摸前端（从修复后网表抽取，真实输入回放） | **PASS**：64 次独立校准提交、90 帧真实快照、190 个保留坐标位、21 个音符门控位全部一致；向量含邻音双指、同键双指与六指场景 | 网表 `ab3db512…`，与基线同一套向量 |
| 显示（坐标图 230400 像素、补丁视频 691200 像素、八周期流水线） | **PASS**，逐像素通过 | 显示 RTL 未改 |
| 显示实际综合网表回放 `tools/check_display_gate.py` | **PASS**：热力图 707127 次逐周期比较、坐标视图 691200 像素 | 两块网表由未改动的 RTL 重新综合 |
| 数字延迟（gate → 首个非零 I²S 字） | 24 组 26.278–182.319 µs | 与 v16 记录逐位一致 |
| 构建缓存回归 `tools/test_build_v17.py` | 11 项全部 ok | 输入变更即失效的规则仍成立 |
| 快速 LUT 等价库 `tools/fast_lut_sim.py` | 1,347,584 次比较通过，覆盖 4096 种六输入 0/1/X/Z | 与原厂库一致 |

延迟说明沿用[延迟交接](../../touch-latency-v16.md)的口径：以上只覆盖“门控到首个非零 I²S 字”，**不含**传感器、I²C 排队、DAC 与可听起音阈值，不能据此宣称整机 <10 ms；本次没有增加任何同步级、缓冲或排队。

## 8. 实板验收清单（尚未执行）

按交接要求，以下由用户执行并记录；在此之前**不能**把本次结果称为“实板修复完成”。

1. 用 Programmer 的 SRAM Program 下载新位流 `synth21_touch_performance_v17_localpins_hdmirst_20261021.fs`。
2. 冷启动 ≥30 次：断电 → 上电 → 等待校准灯全绿 → 确认 HDMI 在预期时间内出图并稳定。SRAM 掉电丢失程序，冷启动需按实际存储方式（重新下载）计次，未加载程序的黑屏不计为故障。
3. 按键复位/重新下载 ≥30 次，记录每次是否一次出图。
4. HDMI 线插拔 ≥10 次，确认重新同步后画面恢复。
5. 持续演奏 ≥30 min：四音色切换、21 音与六音和弦、长按/松键尾音、触摸与蓝牙接管/STOP，确认无卡音、无失联、无复位误清门控。
6. 记录异常现象、发生次数与供电/下载流程。

若出现失败，请保留现象并回退到第 10 节的基线位流。

## 9. 与其他结论的边界

- 本修复不改变“触摸全红”“偶发无声”等历史现象的归因。那些现象此前未被证明与 recovery 路径有关，本次也没有新增证据把它们关联起来。
- 本次没有做模拟音频、示波器端到端延迟或长时间稳定性测试。
- 本次没有扩展音色、触摸算法、键位或手机 App；没有改动任何引脚、时钟频率、采样率、声部数或算法。

## 10. 交付文件与回退

| 文件 | 说明 |
| --- | --- |
| `impl/pnr/synth21_touch_performance_v17_localpins_hdmirst_20261021.fs` | 本次候选位流 |
| `impl/pnr/synth21_touch_performance_v17_localpins_20261021.fs` | 基线位流，未改动，用于回退 |
| `impl/pnr/synth21_touch_performance_v16_pins_20261021.fs` | 上一版接线回退 |
| `docs/validation/v17-hdmi-reset-20261021/` | 本文与时序、资源、引脚、回归原始记录 |

文件指纹：

```text
候选位流  synth21_touch_performance_v17_localpins_hdmirst_20261021.fs
          41,853,024 bytes
          SHA-256 8e6e0b05ba2813e753924b29b3c67519b82ad7ddb3d1b2f9892571dba38573f2

基线位流  synth21_touch_performance_v17_localpins_20261021.fs
          41,853,024 bytes
          SHA-256 9d0d159ba6340ecc95915d79406abf441eca2953cc680fbe71e52cf65c32a528
```

完整指纹（源码、约束、网表、位流、工具）见[指纹清单](fingerprints.json)，引脚与基线逐条一致的对照见[引脚表](pinout.txt)（34 个物理引脚，无差异）。

![复位释放链与 recovery 预算](../../images/hdmi-reset-timing-20261021.png)
