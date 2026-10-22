# Tang Mega NEO 138K 实时多音色合成电子乐器

## v18 触摸起音力度：当前工程入口

当前候选：[下载v18力度位流](impl/pnr/synth21_touch_velocity_v18_20261021.fs) · [使用与试听步骤](docs/touch-velocity-v18.md) · [构建和验证记录](docs/validation/touch-velocity-v18-flat-20261021/result.md)。已完成数字验证及布局布线，**待实板试听，未自动烧录**。接线和顶层`top_touch_performance`不变，Programmer中手动选择这个新文件进行SRAM Program，不沿用GUI保存的旧文件路径。

原三排C3—B5、十触点/21音符声部与四音色保留。每个键在起音时锁存相对触摸力度：轻触小声、较重接触大声，最大等于原版音量；长按后加力不连续改变音量。同键多指合并，松开最后一指才松键；拨弦余音、音区平衡、原引擎参数、蓝牙/网页及自动演奏保持。

最终Logic **86419/138240**、Register **52742/139095**、CLS **60505/69120**、BSRAM **230/340**、DSP **140/298**。普通数据setup **+0.007ns**、hold **+0.181ns**，各时钟数据TNS及违规端点为零，余量仍紧。HDMI沿用现有源码和RESET例外，本轮不处理其物理安全审查问题。

最终源码通过1028个力度算例、90帧真实回放和实际整机前端网表核对（含168位力度）；动态力度5268、满力度兼容5268、保持触摸切音色404个PCM采样与原引擎/独立力度输入对照一致。没有新增采集/识别等待周期；整机到模拟音频的小于10ms要求仍需实测。先空载等校准，再完全松开后分别轻、重触发C4进行试听。

## v17 资源优化与HDMI工作记录（v18基础）

2026-10-21已拉取队友提交`805edb4`并整合本地已跑通的新接线。采用无损显示图块压缩和钢琴参数表混合存储，保留此前拨弦优化、原四音色、三排C3—B5、21路音符声部、触摸算法及蓝牙/网页协议。原资源优化见[队友v17说明](docs/optimization-v17.md)，本地新接线的独立结果见[本轮构建与验证](docs/validation/v17-localpins-20261021/result.md)。

- 当前顶层：`top_touch_performance`；器件：`GW5AST-138B / GW5AST-LV138PG484AC1/I0`。
- 力度前v17候选：[v17本地新接线＋HDMI复位修改位流](impl/pnr/synth21_touch_performance_v17_localpins_hdmirst_20261021.fs)，**待实板验收（冷启动/按键复位/HDMI插拔），未自动烧录**。沿用下方接线表，无须换线；用SRAM Program下载，空载等待校准指示变绿。
- 修复前对照：[v17本地新接线位流](impl/pnr/synth21_touch_performance_v17_localpins_20261021.fs)，保留供回退。[现有接线的回退文件](impl/pnr/synth21_touch_performance_v16_pins_20261021.fs)为v16。[队友原v17](impl/pnr/synth21_touch_performance_v17.fs)和[原v16](impl/pnr/synth21_touch_performance_v16.fs)对应旧接线，文件及历史报告均保留。
- 重建：在本目录执行 `python tools/build_v17.py --gowin C:/Gowin/Gowin_V1.9.12.03_x64/IDE/bin/gw_sh.exe --place 3 --route 0`；工具路径按实际安装位置修改。脚本生成隔离候选，不自动覆盖交付文件。
- 当前新文件的源码、位流、引脚及验证哈希见[修复交付指纹](docs/validation/v17-hdmi-reset-20261021/fingerprints.json)；上一轮本地新接线的清单见[独立清单](docs/validation/v17-localpins-20261021/integration-verified.json)。`tools/verify_release_v17.py`仅针对队友原交付清单，本地引脚已修改，不能用它宣称新文件仍匹配旧清单。
- 图形界面的 `.gprj` 已补齐新模块；手动指定顶层 `top_touch_performance`。交付位流以脚本构建结果为准，**不要沿用旧 `.gprj.user` 中的烧录文件路径**。

本次实际Logic **84951/138240**、BSRAM **230/340**、DSP **140/298**、CLS **60089/69120**；相比本地新接线v16减少2475个Logic、14块BSRAM，DSP不变。

**2026-10-21 DeepSeek HDMI修改后已重新综合并布局布线**：普通数据setup **+0.034ns**、hold **+0.181ns**、最小脉宽 **+3.879ns**；setup/hold违规端点0，资源为Logic 84951、Register 52099。修复前基线为 setup +0.023ns、HDMI recovery **−2.514ns**。修改加入了三个OSER10 RESET端点的false-path，因此recovery/removal“无路径”不能证明复位安全或完整时序闭合；既有复位仿真的相位覆盖也有审查保留意见。原始工作与证据保留在[DeepSeek报告](docs/validation/v17-hdmi-reset-20261021/result.md)，本轮按用户要求暂不继续处理HDMI。PR1014警告仍保留，不作为本次已解决事项。

本轮音频5268采样、保持触摸切音色404采样与原引擎完全一致；钢琴336条参数、两块显示实际网表及新整机触摸网表90帧回放通过。资源优化、引脚和验证结果按本轮报告记录，下方为历史版本。

HDMI工作原整理为[给 DeepSeek 的复位修复交接](docs/hdmi-reset-repair-handoff-20261021.md)：描述当时负余量、具体路径和既有验证，要求保持现有音色、拨弦效果、多指交互、延迟、蓝牙及引脚。2026-10-21已有修改和原始报告，后续审查尚未确认RESET例外的物理依据；v18继承当前实现，不以例外消除报告路径宣称该项已完成验证。

## 历史版本记录（v16 及以前）

**2026-10-21新接线位流已构建，待实板验证**：[下载新接线版](impl/pnr/synth21_touch_performance_v16_pins_20261021.fs) · [构建记录](docs/validation/touch-performance-v16-pin-remap/result.md)。SCL1→T18、SDA1→P16、SCL3→R19、SDA3→PMOD1的Y21（J8-11）；`dbg_err`移到P19，其余引脚不变。复用已验证的v16综合网表重新布局布线，普通数据setup **+0.015ns**、hold **+0.181ns**，各时钟数据TNS和违规端点为零；HDMI复位recovery **-3.626ns**及PR1014仍在，完整时序未闭合。下文接线表对应此新文件；原`synth21_touch_performance_v16.fs`及其历史报告仍对应旧接线，保留供回退。

**v16触摸演奏整合候选已构建，待实板试听。** [下载位流](impl/pnr/synth21_touch_performance_v16.fs) · [使用与实现说明](docs/touch-performance-v16.md) · [资源及时序](docs/validation/touch-performance-v16/result.md) · [验证清单](docs/validation/touch-performance-v16.json)。沿用用户认可的v15位置识别和原三排C3—B5，接入工程现有21路音符声部及四音色；蓝牙音色/音量、网页21键和自动演奏保留。旧触摸路径借用四个低音声部动态改频的问题已改为固定键位对应原声部，高音使用其自身钢琴参数，v6—v10拨弦优化保留。

13项RTL回归、按住切音色和实际综合网表检查通过，5,268+404个PCM采样与原引擎逐采样一致。普通数据setup **+0.023ns**、hold **+0.181ns**，各时钟数据TNS/违规端点为零；BSRAM **244/340**。既有HDMI复位recovery **-3.319ns**及PR1014仍在，完整时序未闭合。首次整合采用与网页相同的固定力度128，尚未启用连续滑音或动态力度。

数字延迟补充仿真：90帧前端识别48–335µs；24组门控到首个非零I²S字26–182µs。均不含完整传感器到模拟输出链路，整机小于10ms尚未实测证明，见[延迟说明](docs/touch-latency-v16.md)。

**v15已由用户实板试用认可，保留为触摸位置识别基线。** [下载位流](impl/pnr/synth21_touch_patches_v15.fs) · [算法与使用说明](docs/touch-patches-v15.md) · [构建验证清单](docs/validation/touch-patches-v15.json) · [实板反馈记录](docs/validation/touch-patches-v15/hardware-feedback.json)。保留原三排C3—B5，最多十条可视化轨迹；左上热力图、右上触点、下半音频活动柱。**触摸暂不驱动声音**，网页21键和原音频引擎保留。

原始30份记录、邻音双指、同键双指及两次六指的RTL回放和网表检查通过；2026-10-20用户反馈位置识别效果“相当不错，暂时可以做为最终版本”。这是本轮使用体验认可，未声称完成逐项六指极限、绝对坐标或力度精度验收。密集触摸仍受单区域12个活跃电极上限约束。普通setup为0.000ns、hold为+0.125ns，既有HDMI复位recovery违规仍在，完整时序未闭合。存储压缩试验未通过数据时序，未合入此下载文件。

**2026-10-19前期实测分析**：[30份触摸记录、综合偏差和初始分指回放](docs/touch-dataset-20261019.md)。已定位并在源码修正几何查表初始化及加权累加两处综合偏差；旧默认顶层仍为四轨迹、原三排音区。该报告中的初始PC圆形模板未通过六指验收，后续改进见上面的v15说明。下面v12/v13的下载文件仍是原构建，不能视为包含本次源码修正。

**v13数据记录工具（独立诊断构建）**：新增[原始触摸采集与回放](docs/touch-capture-v13.md)，按5/10/20ms记录96帧完整电极数据，再经串口/蓝牙逐帧取回。用于验证下一版邻指分离算法，**当前四点映射算法未修复、未扩展六指**；演奏基线仍为下述v12。新构建的资源、时序和验证状态见v13说明及验证清单。

v13已完成构建与七组自动检查，普通数据setup +1.989 ns、hold +0.124 ns，BSRAM 338/340；既有HDMI复位recovery违规及PR1014仍在，全工程时序未闭合。用户现已提供30份实板采集，映射输出缺陷已复现；原构建清单保留构建时的验证状态。网页服务启动后访问 `http://localhost:8123/touch-capture.html`，需先切换至诊断位流并断开旧控制台。[构建清单](docs/validation/touch-capture-v13.json)。

更新日期：2026-10-20。当前交付分支 **`10.19映射`**，保留队友提交`5c7609d`及本地v6–v10音频优化、v11/v12整合、v13采集工具，保留v15位置识别基线并加入v16触摸演奏候选。[当前v16工程入口与交接](docs/touch-performance-v16.md) · [延迟诊断与待测项目](docs/touch-latency-v16.md) · [历史v15交接](docs/project-handoff-v15.md)。旧版本以下历史验证结论不代表v15当前状态。

**v12整合基线：合入全连通区域加权及一对一轨迹匹配，单指多电极改善；邻音双指的合并/分裂和四候选容量竞争仍存在。** 生产RTL的468组区域/质心检查及动态用例已复现：中间电极4→5可将C4/D4两点合并；第五候选可能挤掉已有弱手指。四个十字是四个轨迹/声部，不能仅靠增加显示数量解决。[邻指问题分析与图表](docs/touch-neighbours-v12.md)。本次原样合入上游算法，尚未加入分峰或分合迟滞。

v12基线的触摸发声只接钢琴，最多四点；其他音色仍用网页21键，所有音色保持触点可视化。尚未证明整机控制到音频输出总延迟≤10 ms。v11历史分析见[整合报告](docs/touch-integration-v11.md)。

当前实现与验证见[v10常量化说明](docs/pluck-gain-fold-v10.md)；音区平衡与试听方法见[v9说明](docs/pluck-balance-v9.md)；流水线见[v8说明](docs/pluck-pipeline-v8.md)，余音参数见[v7说明](docs/pluck-release-v7.md)，网页操作与提前截尾修复见[v6说明](docs/pluck-web-v6.md)。

原始21音电平与衰减基线见[v8测量报告](docs/pluck-registers-v8.md)；[v9对比表](docs/validation/pluck-balance-v9/comparison.csv)记录调音后的变化。v10保留v9的平衡曲线和全部测量指标；八度交界的衰减跳变仍保留，v9/v8位流不覆盖。

v12回归：`python tools/check_touch_neighbours.py`；图表：`python tools/report_touch_neighbours.py`。v11历史检查器在源码版本不匹配时停止，以保留原验证记录。

## 当前功能与验证状态

| 项目 | 当前状态 |
| --- | --- |
| 硬件 | Tang Mega NEO 138K / 31005 Dock、9 颗 MPR121、PCM5102、漫步者 MR4 有源音箱 |
| 电容采集 | 三个 I²C 硬件扫描器并行，每路顺序轮询 0x5A、0x5B、0x5C，共108路数据、104块实际电极 |
| HDMI | 左上热力图；右上原点在左下的坐标/3×7音区图；下半21根音频活动柱 |
| 外接音频 | 标准 I²S → PCM5102 → MR4，现有硬件链路已由用户跑通 |
| 原有功能 | 保留多音色实时合成、脱机曲谱自动演奏、板载按键、蓝牙/串口控制 |
| 原外接键盘 | 顶层已移除 74HC165 外接键盘端口，PMOD0 改接触摸板 |
| 网页21键 | v6支持鼠标、电脑键盘、多点触摸和弦；按住门控、松开余音、750 ms失联释放 |
| 拨弦尾音 | v6以完整弦周期判静音，采用24位Q16.8内部状态；不再因两个近零采样误关声部 |
| 旧v12触摸演奏 | 钢琴最多4触点、3×7自然音区、FCW平滑过渡；旧定位存在邻指干扰，仅作历史对照 |
| v16触摸演奏 | 原三排21音符固定对应原声部，四音色及蓝牙控制保留；固定力度128，13项RTL及实际网表通过，待上板试听 |
| v15位置识别基线 | 用户实板试用认可；原三排、最多十条轨迹、初始空载校准；触摸暂不发声，密集区域仍有12电极容量限制 |
| v2 实机反馈 | HDMI 已能显示热力图；大面积覆盖有时出现芯片红灯，偶尔需重新插接才恢复 |
| v3 验证 | 功能仿真和 Gowin 全流程构建通过；用户反馈本次手掌覆盖全绿、无错误 |
| v4 验证 | 100 kHz，28字节快速读取+周期性完整读取；仿真与构建通过，用户反馈正常、灯全绿、回落正常 |
| v5 验证 | 三路扫描器200 kHz，采集策略沿用v4；5项当前配置仿真及Gowin构建通过，用户本轮反馈“没有问题” |
| v6 验证 | 7项RTL回归、网页控制测试、21音整数模型和Gowin构建完成；用户确认不再截断且长按可听出衰减，短按余音仍偏短 |
| v7 调整 | 松键损耗从长按值的4倍降为2倍；用户已试听并接受余音长度；数据setup余量仅0.001 ns |
| v8 优化 | 113,153次有效PCM逐采样对照及三项RTL回归通过；普通数据setup余量提高到1.225 ns；用户本轮上板反馈“没有问题”，仍有既有HDMI复位违规 |
| v9 平衡 | 构建完成，数据setup +0.165 ns；21音42段采样通过、其他音色384帧逐位一致；六音最高音量和21音默认音量测试无削波；仍有HDMI复位违规，待上板试听 |
| v12 整合 | 四项回归和构建完成；setup +0.128 ns、hold +0.124 ns；仍有HDMI复位违规，邻指干扰未修复，未上板 |
| v11 整合 | 11项回归和Gowin构建完成；setup +0.321 ns、hold +0.135 ns；仍有HDMI复位违规，定位原算法未改，待上板 |
| v10 常量化 | 构建完成，setup +0.269 ns，DSP 119→112；105份完整PCM文件、四音色/时刻对照通过；增益路径退出最差25条，其他控制路径仍紧，待上板 |

下半柱图基于音符门控和 PCM 幅度包络，**不是 FFT 实时频谱**，不能单独作为赛题独立谱峰数量的验证依据。

## 下载文件与上板步骤

| 位流 | 用途 |
| --- | --- |
| [synth21_touch_velocity_v18_20261021.fs](impl/pnr/synth21_touch_velocity_v18_20261021.fs) | 当前力度候选：三八度21声部、四音色、独立起音力度；数字验证和数据时序通过，待实板试听 |
| [synth21_touch_performance_v17_localpins_hdmirst_20261021.fs](impl/pnr/synth21_touch_performance_v17_localpins_hdmirst_20261021.fs) | 力度前的v17本地接线＋HDMI修改候选，保留对照；原验证范围见其报告 |
| [synth21_touch_performance_v17_localpins_20261021.fs](impl/pnr/synth21_touch_performance_v17_localpins_20261021.fs) | 修复前基线，保留对照；HDMI recovery −2.514ns |
| [synth21_touch_performance_v16.fs](impl/pnr/synth21_touch_performance_v16.fs) | 历史v16触摸演奏候选：三八度、21个固定音符声部、原四音色及蓝牙控制；旧接线，见v16说明 |
| [synth21_touch_patches_v15.fs](impl/pnr/synth21_touch_patches_v15.fs) | 当前用户认可的位置识别基线；十轨迹、原三排、空载校准；触摸暂不发声，网页21键保留。setup 0.000ns余量紧，既有HDMI复位违规仍在 |
| [synth21_touch_capture_v13.fs](impl/pnr/synth21_touch_capture_v13.fs) | 已用于30份实板记录；映射仍四点且有已确认的综合偏差，不含本次源码修正 |
| [synth21_touch_audio_integrated_v12.fs](impl/pnr/synth21_touch_audio_integrated_v12.fs) | 最新上游连通分组/匹配＋本地音频；数据时序通过，仍有HDMI复位违规，邻指干扰未修复 |
| [synth21_touch_audio_integrated_v11.fs](impl/pnr/synth21_touch_audio_integrated_v11.fs) | 触摸钢琴＋v10拨弦整合候选；数据时序通过，尚有HDMI复位违规，未上板 |
| [synth21_pluck_gain_fold_v10.fs](impl/pnr/synth21_pluck_gain_fold_v10.fs) | 保留的幅度常量化对照版；声音与v9的数字测试输出一致，待上板 |
| [synth21_pluck_balance_v9.fs](impl/pnr/synth21_pluck_balance_v9.fs) | 保留的音区平衡对照版，setup余量+0.165 ns |
| [synth21_pluck_pipeline_v8.fs](impl/pnr/synth21_pluck_pipeline_v8.fs) | 用户已确认可用的声音对照版 |
| [synth21_pluck_release_v7.fs](impl/pnr/synth21_pluck_release_v7.fs) | 用户已接受余音长度的听感对照版 |
| [synth21_pluck_web_v6.fs](impl/pnr/synth21_pluck_web_v6.fs) | 已试听确认截尾修复有效，保留作余音长度对照 |
| [synth21_touch_hdmi_v5_200k.fs](impl/pnr/synth21_touch_hdmi_v5_200k.fs) | 用户已验证的200 kHz回退版，不支持网页手动琴键 |
| [synth21_touch_hdmi_v4_100k.fs](impl/pnr/synth21_touch_hdmi_v4_100k.fs) | 第2步：100 kHz缩短读取；本轮实机正常，保留作回退对照 |
| [synth21_touch_hdmi_v3.fs](impl/pnr/synth21_touch_hdmi_v3.fs) | 保留的100 kHz稳定性诊断对照版 |
| [synth21_touch_hdmi_v2.fs](impl/pnr/synth21_touch_hdmi_v2.fs) | 保留用于回退的显示对照版，仍有触摸掉线问题 |
| [synth21.fs](impl/pnr/synth21.fs) | 原音频/键盘版，与当前触摸版接线不同 |

第一版 `synth21_touch_hdmi.fs` 已反馈 HDMI 无信号，不作为本分支交付文件。

1. 断电，拔掉原外接键盘，断开 STM32 到触摸板的六根 I²C 信号线，按下表连接触摸板。
2. 保留 PCM5102 和蓝牙接线，连接下载器与 HDMI，上电时先不要碰面板。
3. Gowin Programmer 扫描确认 **GW5AST-138B**，选择 **SRAM Program** 下载`synth21_touch_velocity_v18_20261021.fs`。当前接线下可回退到v17本地接线版或v16_pins；历史v15/v5等文件使用旧接线，须按对应版本说明恢复接线后才能对照。
4. 下载后保持供电。SRAM程序断电丢失，重新上电后须再次下载。v18先保持面板空载，等左上九灯及右上校准小灯变绿，再按[v18测试顺序](docs/touch-velocity-v18.md#上板试听)检查轻重重新触发、邻音双指、同键两指及六指发声。
5. v18默认钢琴，停止自动演奏并释放网页琴键后即可触摸发声。用Edge/Chrome打开 `http://localhost:8123/`，连接蓝牙切换音色和音量。网页21键可接管，快捷键低音 `ZXCVBNM`、中音 `ASDFGHJ`、高音 `QWERTYU`；释放网页琴键或退出自动演奏后恢复触摸力度。
6. 长按板载 **KEY0 约1秒**仍可启动原自动演奏。KEY0 短按切音色，KEY1/KEY2 短按调音量，自动演奏时长按 KEY1/KEY2 切曲。

v12大小 **42,340,874字节**，SHA-256：

```text
6f2d8513e3dae62ff2f8e926e1046c6c9b75728e1d5b78b4c9abd5b57841376b
```

v12历史构建：普通setup +0.128 ns、hold +0.124 ns；既有HDMI RESET recovery最差−2.216 ns，完整时序未收敛。BSRAM **322/340**，剩余18块。该版保留当时的上游算法，邻指干扰未修复；当前定位请使用v15。见[邻指分析](docs/touch-neighbours-v12.md)及[构建记录](docs/validation/touch-integration-v12.json)。

v11大小 **42,340,874字节**，SHA-256：

```text
3758ac6226b9f87339a245838c168971c33ecfbb4eb35d64a3fc34dd95d63980
```

v11普通setup +0.321 ns、hold +0.135 ns，HDMI RESET recovery最差−2.416 ns，尚未全时序收敛。BSRAM **320/340**，仅剩20块。位流尚未上板；位置算法原样保留。完整结果见[整合报告](docs/touch-integration-v11.md)和[构建记录](docs/validation/touch-integration-v11.json)。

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

v6 大小 **42,340,874 字节**，SHA-256：

```text
adcf6a0665191afbc8dee6c3d27e338e6b60914388afc0576407411df6929eb1
```

v7大小 **42,340,874字节**，SHA-256：

```text
e62942c2c8d072e8c1f3028765d9cda2fe2f705c267ebb82b23d21121f6abfa0
```

v8大小 **42,085,898字节**，SHA-256：

```text
17a3ab72f35ab8f37f6e2dc0bdb1b3af30da04a639647c803d3239d4780087bc
```

v9大小 **42,085,898字节**，SHA-256：

```text
ab8d76b0514b3c892d9e4b6b9c42fdd1b499c60d263845de1a9bb15b0e3ba8e4
```

v10大小 **42,213,386字节**，SHA-256：

```text
c4e0707440ed66322fd5b17804ae2b1bab207e56d9f820ceb72787bbce3bbfcd
```

详细说明：[v5 200 kHz测试](docs/touch-hdmi-v5-200k.md)、[v4 快速读取](docs/touch-hdmi-v4-100k.md)、[v3 诊断与测试](docs/touch-hdmi-v3.md)、[接线及历史联调](docs/touch-hdmi-bringup.md)、[PCM5102 联调](docs/pcm5102-bringup.md)。

## 接线

### 触摸板：PMOD0 / J9 与 PMOD1 / J8

按板上1脚标记确认方向，不要仅凭插座朝向判断编号。

| 信号 | 触摸板 FPC2 | FPGA 接口 | FPGA 球位 |
| --- | --- | --- | --- |
| SCL1 | 3 | J9-6 | T18 |
| SDA1 | 4 | J9-7 | P16 |
| SCL2 | 6 | J9-9 | T21 |
| SDA2 | 7 | J9-10 | U21 |
| SCL3 | 9 | J9-12 | R19 |
| SDA3 | 10 | PMOD1 / J8-11 | Y21 |
| GND | 11 | J9-3 或 J9-4 | 地 |

FPC2-1 沿用已验证的 **5 V VIN** 供电，板上稳压后的 I²C 上拉为 **3.3 V**。**J9-1/2 是3.3 V，J9-3/4 才是地；不要把5 V接入信号。** IRQ 本版未接，持续轮询。J9-5保留`dbg_key`；J9-6已改作SCL1，`dbg_err`移到J9-11（P19）。PCM5102、蓝牙及其他引脚保持不变。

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
& 'C:\Gowin\Gowin_V1.9.12.03_x64\IDE\bin\gw_sh.exe' build_touch_audio_integrated_v12.tcl
```

输出 `impl/pnr/synth21_touch_audio_integrated_v12.fs`。`build.tcl`、`build_touch_hdmi.tcl`、旧`build_pluck_*`入口都构建当前源码并输出v12，保留v9/v8/v7/v6/v5/v4/v3对照文件。本轮未覆盖工作区原有的IDE输出设置，建议使用上述脚本；IDE若仍指定v3名称，重建会覆盖同名回退文件。修改电极几何后先运行 `python tools/gen_touch_hdmi_map.py`；它依赖 Pillow，从 `web/board-layout.js` 生成地图 ROM，当前 ROM 已提交。

v9音区平衡验证见[复现步骤](docs/pluck-balance-v9.md)，包含其他音色逐位对照、和弦压力测试与21音完整测量。

v8反馈流水线回归（独立于本版逐音增益表）：

```powershell
powershell -ExecutionPolicy Bypass -File sim/run_pluck_pipeline.ps1
```

完整拨弦/网页回归与21音尾音模型分析（仅复现v7两项针对性RTL回归时加 `-ReleaseOnly`）：

```powershell
powershell -ExecutionPolicy Bypass -File sim/run_pluck_web.ps1
python tools/analyze_pluck_tail.py --release-drop 1 --out sim_out/pluck_analysis_v7
```

HDMI 串行器复位回归（上电保持、锁定后释放延迟、同步/异步释放相位扫描、掉锁重锁、重复复位、三通道字对齐与控制符）：

```powershell
powershell -ExecutionPolicy Bypass -File sim/run_hdmi_reset.ps1
```

仿真依赖 Python/Pillow、Icarus Verilog 和 Gowin 官方 GW5A 模型。下面的安装路径按实际位置替换：

```powershell
powershell -ExecutionPolicy Bypass -File sim/run_touch_hdmi.ps1 `
  -Icarus 'C:\iverilog\bin' `
  -Gowin 'C:\Gowin\Gowin_V1.9.12.03_x64\IDE' `
  -TouchBusHz 200000
```

历史触摸主脚本运行9项检查：I²C恢复、九芯片扫描、快速读取/缓存、实际时钟下的扫描间隔对比、1008位跨时钟快照、104电极映射、TMDS串行对齐、顶层音频保留、完整720p画面。历史v3另验证过3项旧触摸模块兼容检查；见[v3验证摘要](docs/validation/touch-hdmi-v3.json)。v4记录见[快速读取说明](docs/touch-hdmi-v4-100k.md)，当前测试速率与结果见[v5提频说明](docs/touch-hdmi-v5-200k.md)。完整画面仿真耗时数分钟。

下图使用人工测试数据，**不是实机照片**：

![v3 HDMI 仿真](docs/images/touch-hdmi-v3-simulation.png)

## 已知问题与下一步

- **HDMI 串行器复位已在数字层面收敛，实板尚未验收。** 原 `pixel_clk → pixel_clk_5x` recovery 违规（−2.514ns）经查是 OSER10 异步 `RESET` 引脚上的无效检查：时钟树插入延迟差 1.535ns 已超过 1.333ns 的捕获关系，任何布局都不可闭合。修复只增加复位寄存器初值（INIT=1）并对三条通道的 `RESET` 引脚各加一条定点 `set_false_path`；修复后 setup +0.034ns、hold +0.181ns、脉宽 +3.879ns、无 recovery/removal 端点。**冷启动、按键复位、HDMI 插拔仍需按[报告第8节](docs/validation/v17-hdmi-reset-20261021/result.md)实测。**
- **持续观察触摸稳定性。** 用户已反馈v3手掌覆盖全绿、无错误，v4正常、灯全绿、回落正常，v5本轮“没有问题”；此前掉线的硬件根因仍未定位，尚无长期和全部工况的验证结论。
- **v12尚未全时序收敛。** 数据setup +0.128 ns、hold +0.124 ns；HDMI复位recovery最差−2.216 ns；BSRAM 322/340。邻指分合和候选截断问题已复现但未修复，见[分析报告](docs/touch-neighbours-v12.md)。
- **v11尚未全时序收敛。** 数据setup +0.321 ns、hold +0.135 ns；HDMI复位recovery最差−2.416 ns。BSRAM 320/340，后续扩展需关注存储余量；详见[整合报告](docs/touch-integration-v11.md)。
- **v10对照版时序记录。** 普通数据setup +0.269 ns、hold +0.181 ns；DSP降到112，PCM与v9逐位一致。setup改善有限，新的最紧路径为音色/触发到弦状态控制；像素域Fmax降至76.997 MHz，实际75 MHz未变。HDMI RESET recovery仍有3个违规端点，最差-3.623 ns，PR1014仍在；详见[v10记录](docs/validation/pluck-gain-fold-v10.json)。
- **v9历史时序。** 普通数据setup最差+0.165 ns、hold +0.181 ns、最小脉宽通过；3个HDMI RESET recovery端点仍违规，最差−3.459 ns，PR1014仍在。setup余量低于v8，不能称为全时序通过；详见[v9验证记录](docs/validation/pluck-balance-v9.json)。
- **v8历史时序。** v8于2026-10-18 22:53完成构建，普通数据setup最差 +1.225 ns、hold +0.181 ns，最小脉宽通过；v7最紧的弦反馈路径已拆开。仍有3个HDMI串行器RESET recovery违规，最差 −2.977 ns，以及输入时钟PR1014通用布线告警，不能称为全时序收敛；详见[v8验证摘要](docs/validation/pluck-pipeline-v8.json)。v7历史结果见[上版验证](docs/validation/pluck-release-v7.json)。
- **演奏延迟未验证。** v5在52.5 MHz时钟配置的仿真中，保持快速读取策略，100→200 kHz使同一芯片平均更新间隔由10.16 ms缩到4.96 ms，本次正常测量窗口最大5.23 ms；维护、缓存过期和故障处理还会增加间隔。这不是触摸到音频输出的实测值，不能作为整机 ≤10 ms 的达标证明。v11已接钢琴映射，但尚未实测整机演奏延迟。
- v5／200 kHz已有用户上板反馈；v6已确认截尾修复有效；v7余音长度已被用户接受。v8优化反馈流水线，2026-10-18用户本轮上板反馈“没有问题”，作为当前可用对照基准；尚未完成全面长期稳定性验证。v9仅调整拨弦增益，尚待实机试听；默认音量5的21音测试通过，最高音量7的极端21音齐奏仍可能限幅。v11合入队友钢琴映射；连续滑音和颤音还需改善定位与音高映射，音频应直接消费采集结果，不等待 HDMI。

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
