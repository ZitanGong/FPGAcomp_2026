# v10：固定包络幅度常量化

日期：2026-10-19。目标是保留v9的PCM数值与输出时刻，缩短其新增的增益计算路径。
v9位流和原始PCM均保留作为对照。本轮没有修改音区平衡表、激励、弦反馈或松键损耗。

## 为什么这样改

v9最差普通数据setup为+0.165 ns，关键路径从全局音色控制经过包络选择、增益乘法、
舍入进位链，最后到达声部乘法器的输入寄存器。改用非单位增益后，原先可以简化的部分乘法
变为动态计算，DSP用量从v8的112增加到119。

原来的公共表达式：

```verilog
selected_env = (timbre==2 || timbre==3) ? 65535 : adsr_env;
active_gain = (timbre==2) ? KS_NOTE_GAIN : NOTE_GAIN;
tracked_amp = selected_env * active_gain + 16384;
```

拨弦与钢琴的包络固定为65535，增益是每个声部的编译期参数。因此改成：

- 拨弦：编译期计算`65535 * KS_NOTE_GAIN + 16384`。
- 钢琴：编译期计算`65535 * NOTE_GAIN + 16384`。
- 另外两种音色：保留运行时`adsr_env * NOTE_GAIN + 16384`，系数是编译期常数。
- 运行时从这三个结果中选择，随后沿用原来的`[30:15]`截位和寄存器时刻。

生产RTL只修改`voice.v`的这一段幅度表达式，`synth21.v`增益表与v9相同。
保持33位无符号计算、舍入常数16384、原有截位，未增减寄存器或改变CE、valid。
两个固定包络分支也一起常量化，避免继续在乘法前通过音色选择满包络。
本轮没有扩宽原增益范围；边界测试只验证原有截位语义，不能解释为支持无失真正增益。

## 与v9逐采样对照

冻结`sim/reference/voice_v9.v`和`synth21_v9.v`，只用于仿真，不加入Gowin工程。

| 检查 | 覆盖 | 结果 |
| --- | --- | --- |
| 幅度表达式 | 65536个包络值×4音色×26组增益，含21组实际参数和5组边界参数 | 6,815,744个完整33位结果一致 |
| 动态声部对照 | 21音实际参数、四种音色、音色/门控在流水线中途切换、重复触发、复位；8/11/1024时钟采样间隔 | PCM、valid、幅度与弦状态一致 |
| 完整录音对照 | 21音×长按/150 ms短按，各约5.2秒；另有真实采样间隔短段 | 105份二进制文件逐字节一致 |
| 最终混音对照 | 4音色、21音和弦、独立松键、重复触发、音量与削波标志，实际CE=1024 | 512个混音帧及valid一致 |
| UART集成 | 实际UART指令、和弦、余音、自动演奏、STOP与PCM5102时钟 | 通过 |

105份文件包含声部输出和最终混音输出，共 **22,426,824个16位PCM值**。
42段正式音频每通道合计11,197,284采样，全部测量行与v9相同；音区起音RMS极差仍为6.406 dB。
额外采样包含21音真实1024时钟间隔长按/提前松键，与16时钟加速仿真对照的短段。

因此对这些测试输入，新旧的数字波形及有效时刻一致；本轮没有引入额外音频采样延迟。
这些是针对测试输入的等价验证，不是对所有输入序列的形式证明，也不是实机模拟录音。

证据：[PCM校验](validation/pluck-gain-fold-v10/pcm-equivalence.json)、
[幅度穷举](validation/pluck-gain-fold-v10/tb_amp_fold_exhaustive.log)、
[动态声部](validation/pluck-gain-fold-v10/tb_pluck_gain_fold.log)、
[完整混音](validation/pluck-gain-fold-v10/tb_gain_fold_synth.log)、
[UART集成](validation/pluck-gain-fold-v10/tb_web_audio_top.log)、
[v10音频指标](validation/pluck-registers-v10/metrics.json)。

## 复现

```powershell
python tools/check_pluck_gain_fold.py
python tools/measure_pluck_registers.py --raw sim_out/pluck_registers_v10 --report docs/validation/pluck-registers-v10 --label v10
python tools/verify_gain_fold_capture.py
& 'C:\Gowin\Gowin_V1.9.12.03_x64\IDE\bin\gw_sh.exe' build_pluck_gain_fold_v10.tcl
python tools/record_pluck_gain_fold_v10.py
```

完整PCM对照需要保留本地`sim_out/pluck_registers_v9/`历史采样。脚本先核对旧、新文件校验和，
不会使用当前源码覆盖重算v9基线。运行完整测量请显式指定上述v10输出目录，避免沿用旧版默认路径。
原始PCM与WAV保存在被Git忽略的`sim_out/pluck_registers_v10/`。

## 下载与硬件复核

候选：[synth21_pluck_gain_fold_v10.fs](../impl/pnr/synth21_pluck_gain_fold_v10.fs)。
保留对照：[v9位流](../impl/pnr/synth21_pluck_balance_v9.fs)。

使用Gowin Programmer的SRAM Program下载后，重新点击网页“拨弦”，按与v9相同的音量试听。
本版以音色不变为目标，不需要重新确定音区曲线。检查HDMI、蓝牙/串口琴键及外接PCM5102均正常。
v9极端“最高音量21音齐奏”的饱和行为保留，本轮没有新增限制器。
没有修改HDMI复位逻辑或时钟约束；全时序是否收敛以本版最终报告为准。

## 最终构建结果

Gowin全流程退出码0，位流大小 **42,213,386字节**，SHA-256：

```text
c4e0707440ed66322fd5b17804ae2b1bab207e56d9f820ceb72787bbce3bbfcd
```

| 指标 | v9 | v10 |
| --- | ---: | ---: |
| 普通数据最差setup余量 | +0.165 ns | +0.269 ns |
| 普通数据最差hold余量 | +0.181 ns | +0.181 ns |
| 音频域Fmax | 52.960 MHz | 53.252 MHz |
| 像素域Fmax | 84.555 MHz | 76.997 MHz |
| DSP | 119 | 112 |
| Logic | 67,676 | 67,512 |
| 寄存器 | 39,710 | 39,710 |
| BSRAM | 289 | 289 |

**减少7个DSP，输出保持一致；全工程setup改善仅0.104 ns，仍然偏紧。**
实际音频域52.5 MHz、像素域75 MHz保持原值，表中Fmax不是本轮实际提频。
最小脉宽余量+3.879 ns。像素域Fmax比v9降低，也反映了整体布局布线的变化；
不能只看DSP减少就推断所有路径都会变快。

v9原来的增益乘法路径已不在最差25条setup报告中。新最差路径从`timbre_1_s19/Q`
到`V[18].u_voice/ks_cycle_peak_6_s0/RESET`，是音色/触发条件驱动弦状态的同步控制路径。
报告随后还有像素域`v_pos`到触摸快照前台寄存器CE的路径（余量约+0.345 ns）。
下一轮若要进一步增加整机余量，需要分别检查这些控制信号的扇出、组合条件和物理布线，
不能继续通过修改固定增益系数来解决。

**全时序仍未收敛**：既有HDMI串行器RESET recovery仍有3个违规端点，
最差-3.623 ns；PR1014仍在。没有放宽约束、增加假路径或修改HDMI复位逻辑。
本版作为待上板候选交付，不能称为全时序通过或已恢复v8的+1.225 ns余量。

原始证据：[构建与验证摘要](validation/pluck-gain-fold-v10.json)、
[时序表](validation/pluck-gain-fold-v10/sta-summary.txt)、
[资源表](validation/pluck-gain-fold-v10/pnr-summary.txt)、
[构建末尾日志](validation/pluck-gain-fold-v10/build-tail.txt)、
[仅v9到v10的RTL差异](validation/pluck-gain-fold-v10/voice-v9-to-v10.patch)、
[源码范围检查](validation/pluck-gain-fold-v10/source-scope.txt)。

动态声部对照共有113,153次有效PCM比较。
原v9位流校验和已重新核对，未覆盖。v10尚待实机验证。
