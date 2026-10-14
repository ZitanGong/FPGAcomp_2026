# 2026-10-06 单音参考录音拟合钢琴

本说明为此前 12 泛音版本的历史记录。当前已更新为 16 泛音分音区模型，
见 [当前模型](piano-register-model.txt)，下载文件为 `ao_0_piano_register_v3.fs`。

参考文件：项目上级目录 `钢琴长按短按.wav`，48 kHz、双声道浮点、5.20077 s。
分析时转为单声道；两次起音约在 0.201 s 和 3.865 s。
音源是实体钢琴、软件钢琴还是其他设备尚未由用户确认。频谱具有明显非整数倍
泛音，按用户“学习并修正音色”的请求作为目标参考拟合。

## 实测与估计

基频约 262.10785 Hz，接近 C4。第 2、4、8、12 泛音约为 524.498、1050.874、
2118.067、3216.830 Hz。与严格整数谐波不同，独立相位累加器才能保留这些频率。
低阶泛音估计的弦刚度系数 B 约 0.000315，仅用于识别频谱峰；HDL 使用每条泛音
直接测得的频率比例。按 MIDI 音符表演奏仍保持工程的基础音高，不整体复制
参考录音相对于标准 C4 的调音偏差。

前 12 条泛音的幅度用非负双指数拟合：

`A_h(t) = a_fast,h * exp(-t/tau_fast,h) + a_slow,h * exp(-t/tau_slow,h)`。

拟合窗口为起音后约 40 ms 至 2.6 s，分析窗 60 ms、步长 50 ms。
快慢时间常数通过网格搜索选择，不能理解为高精度物理辨识。
第 1、2 泛音拟合相对误差约 5.3% 和 3.1%；部分较弱泛音误差更大。
全部数值、相位和拟合误差保存在 `piano-reference-fit.json`。

短音的基频幅度更接近有限线性释放曲线，估计释放持续约 0.61 s。
反推松键时刻约起音后 10 ms，但未录制 gate 信号，松键时刻、演奏力度与音源
后处理无法唯一分离。这是试听参数，不是已确定的真实钢琴松键模型。
长音末端几乎突然截止，不能仅凭文件判断是松键、编辑截断还是音源自身处理。
当前长按和短按采用相同释放规则，不根据按住时长制造未经确认的特殊断音行为。

## FPGA 实现

`piano_modal.v` 为每个声部保存 12 个 32 位相位、12 对 Q16.8 幅度状态。
频率比例为 Q16 定点，逐样本衰减系数为 Q24 定点。
数学正弦 ROM 1024×16 bit；参数 ROM 16×144 bit，含 12 条有效参数。
ROM 只存正弦与参数，没有参考录音 PCM、连续录音段或推流。
参数表强制映射为逻辑 ROM，避免宽度 144 bit、深度仅 16 的小表在每声部
浪费多个块 RAM。映射属性依据 [GowinSynthesis 用户指南](https://cdn.gowinsemi.com.cn/SUG550E.pdf)。

每声部按 6 个 fabric clock 处理一个泛音，12 条加输出约 74 clock。
21 个声部并发处理各自状态，全部在 1024 clock 的采样周期内完成。
`voice.v` 读取前一个音频帧的钢琴结果，增加约 19.5 us 算法延迟，保持现有
混音 valid 管线。计算预算不等于经过布局布线验证的时序，也不等于实测系统延迟。

起音采用约 1 ms 增益渐入；松键采用 Q16.16 有限线性包络，31232 个样本后归零。
幅度状态衰减至亚 LSB 时终止，不引入任意略微失谐的复制弦来模拟拍频。
初始化各条泛音振幅绝对值之和不超过 30000，单声部预留饱和余量。
整机高音量和多声部仍可能触发现有混音饱和，须线路录音检查。

## 复现

在项目根执行：

```powershell
python tools/analyze_piano.py ../钢琴长按短按.wav --output docs/piano-reference-fit.json
python tools/gen_piano_model.py
python tools/render_piano_model.py
```

分析工具依赖 NumPy / SciPy；预览额外依赖 Matplotlib，均不运行在 FPGA。
预览位于 `sim_out/piano_reference/piano_model_preview.wav`，先长音后短音，
用于模型试听，不代表实际板卡模拟输出。数值检查包含 C3/C4/C6、输出范围、
释放归零；没有覆盖 FPGA 上的时序和全部 RTL 行为。
`sim/tb_piano_modal.sv` 检查计算期限、发声、释放、重触发、退出音色。
`sim/tb_piano_polyphony.sv` 检查四音和 21 音并发、独立相位、计算期限及默认音量 5
条件下无削波，采用顶层 GAIN=3、SHIFT=6。
可以执行 `sim/run_piano.ps1 -Icarus <iverilog的bin目录>`。

2026-10-06 已完成：

- `tb_piano_modal` PASS：80 fabric clock 内计算完成；触发、释放、重触发与禁用。
- `verify_piano_rtl.py` PASS：31,812 个 RTL 样本与整数预览模型逐样本完全一致。
- `tb_piano_polyphony` PASS：四音与 21 音、独立相位、计算期限、默认增益/音量 5 无削波。
- 原 `tb_quality` PASS：原正弦输出及松键后数字零保持正常。
- 数值预览检查 C3/C4/C6、输出范围及有限释放归零。

上述验证不代表实际线路录音、全部音色回归或板上延迟实测。RTL 仿真使用
FPGAwars 便携 Icarus Verilog，下载仅位于工作区 `tmp/piano-iverilog`，未系统安装。

## 最终构建验证

2026-10-06 18:44，Gowin V1.9.12.03 综合、布局布线、GAO 位流生成完成。
下载：`impl/pnr/ao_0_piano_reference.fs`，41,724,870 字节，来自本次 `ao_0.fs`。
SHA256：`D5118ADEF2817B3DCD02FDC1BD0E1FA3D99FFA9E4F5E8B8E34700A7E9F4E5029`。
GAO 继续使用 `src/touch_dbg.rao`。

- Logic 68052/138240（50%），Register 42710/139095（31%），无逻辑锁存器。
- BSRAM 222/340（66%），DSP 249/298（84%）。较高 DSP 占用限制后续扩展。
- 标称处理时钟 52.500 MHz，Fmax 52.571 MHz，最差 Setup Slack 0.026 ns。
- 处理时钟及 GAO TCK 的 Setup/Hold 负裕量端点均为 0。
- 综合与 PNR 日志无 RTL/PNR warning/error。工具启动时用户缓存 sh.log 无权限
  写入，工程内日志、报告和位流生成正常。

时序裕量很小，最差路径为触摸表达控制到风琴弯音乘法通路；不能据此保证内部
OSC 实际频差、所有温压条件下稳定。后续可给该控制通路增加流水寄存器改善裕量。
当前未向硬件下载，仍需用户烧录验证实际音色、低音响度、模拟输出和多复音。

## 范围限制

只用一个 C4、一个主要演奏力度拟合，低音和高音使用同一组比例与衰减外推。
未分别识别多弦拍频、击弦噪声、琴体共振、混响、踏板和力度层。
这次修正针对频谱结构和逐泛音衰减，不声称完整复原原音源。
后续应补 C3/C5 长短音及不同力度，并同步记录松键时刻。

方法参考：Szeto & Wong, DAFx 2013,
[Source separation and analysis of piano music signals using instrument-specific model](https://www.dafx.de/paper-archive/2013/papers/18.dafx2013_submission_67.pdf)。
该研究支持用独立非谐和泛音及随时间变化的幅度建模；本项目没有复制其完整
识别系统，也没有将论文参数冒充参考录音测量值。
