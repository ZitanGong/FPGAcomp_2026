# v16延迟诊断与实测交接

当前没有整机触摸到模拟音频输出的实测值，尚不能确认总延迟小于10ms。以下为2026-10-20对交付v16源码进行的补充数字仿真，结果见[完整记录](validation/touch-performance-v16/latency-check.json)。没有改动生产RTL或重新生成位流。

| 范围 | 样本 | 结果 |
| --- | --- | --- |
| 空闲前端收到fresh提交→音符识别完成 | 30份记录各取前3帧，共90帧 | 48.019–334.705µs，平均84.881µs |
| 音频核心门控→首个非零PCM | 四音色、C3/C4/B5、两种采样相位，共24组 | 20.411–176.452µs |
| 同一门控→首个完整非零左声道I²S字 | 同上，实际解码BCK/LRCK/DIN | 26.278–182.319µs |
| 其中钢琴门控→I²S字 | 6组 | 64.602–182.319µs |

前端仿真按52.5MHz将时钟数换算为时间；音频仿真使用同一名义时钟和生产版本的PT8211采样使能、外接标准I²S发送器。测试bench的原始字节哈希保存在记录中。

这些是所测样本的范围，不是全输入最坏情况界限。前端从空闲状态开始，不包含忙时排队、传感器滤波或I²C；音频从`audio_core.ext_gate`开始，不包含触摸识别和顶层控制权交接。首个非零数字样本也不等于可听起音，包络和检测阈值会影响后者。

## 复现现有诊断

已有延迟bench归档为`sim/tb_latency_frontend.sv`、`sim/tb_latency_audio.sv`。使用本机Icarus路径配置，从仓库根目录运行：

```powershell
python tools/check_touch_latency_v16.py --group audio
python tools/check_touch_latency_v16.py --group frontend
```

音频组无需原始触摸记录。前端组需要本地`sim_out/touch-patches-v15/calibration-vectors.hex`和`frontend-vectors.hex`，来源及生成注意事项见[v16交接说明](touch-performance-v16.md)。缺少时工具会停止，不会标记为通过。输出只写本地`sim_out/touch-performance-v16/latency/`，不覆盖已归档证据。

## 完整链路尚需计入的部分

- 当前MPR121的`0x5D=0x20`：SFI=4、ESI=1ms，滤波数据按4ms周期更新。更新周期不是每次触摸的固定检测延迟。[NXP数据手册](https://www.nxp.com/docs/en/data-sheet/MPR121.pdf)、[滤波与时序说明](https://www.nxp.com/docs/en/application-note/AN3890.pdf)。
- 200kHz三路并行采集的[既有回归](touch-hdmi-v5-200k.md)测得同一芯片平均提交间隔4.963ms，窗口内4.372–5.225ms。它不是触摸到输出延迟，也不是包括重试在内的最坏上限；读取快照时点同样影响等待时间。
- PCM5102系列模拟输出还包含DAC滤波延迟。按PCM5102A手册，当前约51.27kHz采样率下常规滤波约0.4ms量级，低延迟滤波约0.068ms；需核实实际芯片版本和FLT电平，不能将群延迟直接当作可听起点。[TI数据手册](https://www.ti.com/lit/ds/symlink/pcm5102a.pdf)。
- 如果终点是MR4实际声压，还需计入音箱自身和声传播；室温下1米传播约2.9ms。

## 下次实板测量

1. 用模拟开关接入小电容制造可重复输入，响应幅度调到普通手指范围。示波器CH1记录开关控制边沿，作为电容输入阶跃的起点。
2. CH2接PCM5102的L/R线性模拟输出。固定音色、音符、音量和起音判定阈值，测输入边沿到输出起音的时间。该测量覆盖传感器、I²C、FPGA及DAC。
3. 至少重复100次，覆盖低/中/高音、四音色、单指/多指，以及长时间静音后的首音；记录最小值、中位数、P95、最大值和超过10ms的次数。有限样本最大值不能替代全工况保证。

若用现有`dbg_key`或额外导出的note_on作为触发，只能测识别后的音频通路，不能写成手指到发声总延迟。若以麦克风测MR4，需单独注明距离、传播时间及录音设备延迟。
