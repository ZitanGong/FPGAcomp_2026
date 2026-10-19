# v9：拨弦音区平衡试听版

本页保留v9历史记录；当前CLI入口已跟随v10输出名称，使用v9请下载保留位流。

日期：2026-10-18。本轮只修改`synth21.v`的`ks_note_gain`函数。
保留用户已接受的v7余音参数、v8反馈流水线，以及原有v8位流。

## 与真实吉他的关系

真实吉他的响度和频谱受初始弦位移、拨弦位置、拨片、琴体响应共同影响。
[ASA的拨弦实验](https://acoustics.org/pressroom/httpdocs/160th/carral.html)说明了拨片、弦位移
与音量及亮度的关系；[UNSW吉他介绍](https://newt.phys.unsw.edu.au/music/guitar/guitarintro.html)
及[琴体模态资料](https://phys.unsw.edu.au/music/guitaracoustics/modes.html)说明了琴体辐射和
空气共振如何改变不同频率的输出。这些资料不提供适用于所有吉他的逐音目标电平表。

本版没有使用某把吉他录音标定，也没有新增琴体模型；不是“真实吉他等响度校准”。
这是当前乐器的温和调音：减轻低音压过高音，保留约6 dB的整体差异，以及原有单音个性。
6 dB是本项目的试听起点，不是文献给出的吉他标准。

## 增益与量化结果

按真实半音距离，从C3的−6 dB平滑过渡到B5的0 dB：

```text
semitone_offset = MIDI(note) - MIDI(C3)
gain_dB = -6 + 6 * semitone_offset / 35
gain_Q15 = round(32768 * 10^(gain_dB/20))
```

这是编译期常数表，没有运行时AGC、压缩器或逐音自动归一化。每音增益固定，
不改激励、延迟长度、循环滤波、损耗或释放档位，不增加流水线或音频采样延迟。

| 音符 | 相对v8的增益变化 | v8起音相对C4 | v9起音相对C4 |
| --- | ---: | ---: | ---: |
| C3 | −6.00 dB | +3.21 dB | +1.15 dB |
| C4 | −3.94 dB | 0 dB | 0 dB |
| C5 | −1.89 dB | −3.42 dB | −1.36 dB |
| A5 | −0.34 dB | −6.88 dB | −3.29 dB |
| B5 | 0 dB | −9.20 dB | −5.25 dB |

同为20～120 ms去直流RMS，音域最大差从 **12.407 dB降至6.406 dB**。
逐音实测电平变化与设计增益的误差小于0.025 dB。
固定音量5时整体中低音变轻，B5没有被放大；相对C4的改善不代表高音绝对增益提升。

现有`voice.v`的16位无符号`amp`已在单位增益附近用尽范围，直接把`KS_NOTE_GAIN`
提高到32768以上会使该路径截位。因此本版使用16423～32768的衰减系数，
也避免额外放大高音瞬态。若将来需要正增益，应另行扩宽并验证路径。

![v8与v9电平比较](validation/pluck-balance-v9/balance_comparison.png)

完整数据：[比较表](validation/pluck-balance-v9/comparison.csv)、
[比较JSON](validation/pluck-balance-v9/comparison.json)、
[v9测量](validation/pluck-registers-v9/metrics.json)、
[逐采样校验](validation/pluck-registers-v9/verification.json)。

## 已完成的数字测量

- 21音各录长按/150 ms短按约5.2秒，共42段、11,197,284个声部采样，与独立弦循环模型逐位一致。
- 同样数量的最终混音采样通过独立整数运算检查。
- 全部21音的256采样真实1024时钟间隔对照，包括提前松键，两个PCM通道均一致。
- 各音的长按/松键下降20 dB时间，在约10 ms步进下与v8相同；弦状态结束采样数未改变。
- 降低电平后达到噪声、量化门限的时刻可能提前，不能承诺同一音箱音量下的可闻余音完全不变。
- `voice.v`、`mix21.v`源码未修改；其他音色不使用本次修改的增益表。
- UART到顶层PCM、余音、自动演奏、STOP与PCM5102时钟回归通过。

这是数字仿真，不是硬件录音，不覆盖所有音符组合与触发相位。
其他三种音色的逐采样回归、压力测试和时序结果见下方最终结果。
本轮没有接入触摸到音频的映射，也没有处理八度交界的衰减跳变。

## 下载与试听

候选：[synth21_pluck_balance_v9.fs](../impl/pnr/synth21_pluck_balance_v9.fs)。
对照：[synth21_pluck_pipeline_v8.fs](../impl/pnr/synth21_pluck_pipeline_v8.fs)。

1. 使用Gowin Programmer的SRAM Program下载v9，重新点击网页“拨弦”，停止自动演奏。
2. 先用相同音量5比较Z/A/Q/U（C3/C4/C5/B5）。预期低音减轻、高音相对更清楚。
3. 若想以C4响度近似对齐，可用v8音量5、v9音量7：24/14的音量增益约+4.68 dB，
   抵消v9 C4的−3.94 dB后仍高约0.74 dB，并非精确对齐。不要只以更响来判断优劣。
4. 听上行、下行音阶及A/D/G和弦，关注高音清晰度、低音是否过薄。

本地试听文件在`sim_out/pluck_registers_v9/audio/`：

- `AB_v8_v9_release_same_volume5.wav`：固定原始音量5，每音先v8、后v9。
- `AB_v8_v9_release_C4_matched_listening_only.wav`：给v9合辑统一增加约3.94 dB，精确对齐C4。
  这个公共增益只用于试听文件，未应用到FPGA，也未逐音归一化。
- 另有长按合辑。顺序均为C3、C4、C5、A5、B5，每版每音约5.2秒，间隔0.3秒。

## 复现

```powershell
python sim/test_pluck_register_metrics.py
powershell -ExecutionPolicy Bypass -File sim/run_pluck_balance.ps1
python tools/measure_pluck_registers.py --raw sim_out/pluck_registers_v9 --report docs/validation/pluck-registers-v9 --label v9
python sim/check_pluck_register_captures.py --raw sim_out/pluck_registers_v9 --report docs/validation/pluck-registers-v9
python tools/compare_pluck_balance.py
& 'C:\Gowin\Gowin_V1.9.12.03_x64\IDE\bin\gw_sh.exe' build_pluck_balance_v9.tcl
python tools/record_pluck_balance_v9.py
```

比较脚本需要保留v8原始PCM，先检查历史采样校验和；不会用v9源码覆盖重算v8指标。
冻结的`sim/reference/synth21_v8.v`仅用于仿真。
上述为v9历史命令；当前CLI入口跟随v10输出名称，重建v9需还原相应源码。IDE仍保留用户原有v3设置，当前建议使用专用v10脚本。

## 最终构建与压力测试结果

其他三种音色共384帧与冻结v8的PCM和valid逐位一致。完整synth21压力测试累计51,200个拨弦帧：

| 测试输入 | 音量 | v8削波采样 | v9削波采样 | v9饱和前峰值 |
| --- | ---: | ---: | ---: | ---: |
| 六音和弦 C3/E3/G3/C4/E4/G4 | 7 | 0 | 0 | 9668 |
| 21音同时触发 | 7 | 3 | 1 | 43018 |
| 逐个音错开触发 | 7 | 0 | 0 | 5741 |
| 21音反复触发 | 7 | 60 | 20 | 43018 |
| 21音同时触发 | 5 | 1 | 0 | 25094 |

每场景记录10,240采样帧，不代表全部可能组合。最高音量全21音的极端瞬态仍可饱和；
本版没有增加限制器或通过改变全局混音增益消除此情况。默认音量的该测试约有2.3 dB峰值余量。

Gowin全流程退出码0，位流大小 **42,085,898字节**，SHA-256：

```text
ab8d76b0514b3c892d9e4b6b9c42fdd1b499c60d263845de1a9bb15b0e3ba8e4
```

普通数据setup最差 **+0.165 ns**，hold **+0.181 ns**，
最小脉宽 **+3.879 ns**。普通数据检查通过，但setup余量低于v8的+1.225 ns，
当前最紧路径从音色控制寄存器到V[0]声部乘法输入；不能把本版称为时序裕量优化。
音频域Fmax 52.960 MHz，实际时钟仍52.5 MHz。

**全时序仍未收敛**：既有HDMI串行器RESET recovery仍有3个违规端点，
最差-3.459 ns；PR1014通用时钟布线告警仍在。没有放宽约束或增加假路径。
HDMI复位逻辑未修改，物理布局变化使本次报告的数值与v8不同，需要实机复核。

资源为Logic 67,676、寄存器39,710、
BSRAM 289/340、DSP 119/298。
与v8相比增加113个Logic、7个DSP，寄存器和BSRAM不变。

最终记录：[验证摘要](validation/pluck-balance-v9.json)、
[时序表](validation/pluck-balance-v9/sta-summary.txt)、
[资源表](validation/pluck-balance-v9/pnr-summary.txt)、
[和弦与其他音色回归](validation/pluck-balance-v9/tb_pluck_balance_v9.log)、
[UART到音频](validation/pluck-balance-v9/tb_web_audio_top_v9.log)、
[源码范围检查](validation/pluck-balance-v9/source-scope.txt)。

v8位流SHA-256已重新核对，未覆盖。v9尚未由本任务下载到硬件，作为待试听候选版交付。
