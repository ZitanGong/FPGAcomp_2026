# v8：拨弦反馈流水线

本页保留v8历史构建与验证；当前CLI入口已跟随v10输出名称，试听v8请使用本页保留位流。

日期：2026-10-18。用户已接受v7的松键余音长度，本轮保留该参数和声音，拆开弦反馈的长组合路径。
基准为[`v7`](../impl/pnr/synth21_pluck_release_v7.fs)，SHA-256为
`e62942c2c8d072e8c1f3028765d9cda2fe2f705c267ebb82b23d21121f6abfa0`。

新文件：[`synth21_pluck_pipeline_v8.fs`](../impl/pnr/synth21_pluck_pipeline_v8.fs)。
最终构建、资源与时序见[验证记录](validation/pluck-pipeline-v8.json)。2026-10-18用户上板后反馈“好 没有问题”，v8作为当前可用对照基准。

位流于2026-10-18 22:53生成，大小42,085,898字节，SHA-256：

```text
17a3ab72f35ab8f37f6e2dc0bdb1b3af30da04a639647c803d3239d4780087bc
```

## 为什么拆

v7最差普通数据setup仅 +0.001 ns，从F5声部的弦状态RAM输出，经平均、符号/幅值处理、
损耗舍入、减法后回写RAM。它在一个52.5 MHz时钟周期内完成，约19.05 ns，余量很窄。

v8在`voice.v`加入受有效信号控制的寄存器边界：

```mermaid
flowchart LR
  R["CE：读取弦RAM"] --> A["+1时钟：平均值与门控快照"]
  A --> B["+2时钟：幅值"]
  B --> C["+3时钟：舍入损耗"]
  C --> W["+4时钟：反馈回写RAM"]
  A --> P["保留原时刻的弦输出、静音判定及PCM通路"]
```

原版在读取后第1时钟写回，新版在第4时钟写回，增加3个fabric时钟约57.14 ns。
平均值、门控对应的损耗档位及写地址保持到回写完成；下一音频采样在1024个时钟后到来，
因此同一个采样的反馈在下一次读取前已经完成。寄存器边界使用`syn_preserve`保留。

`ks_out`、`ks_z1`和整弦静音判定仍在读取后第1时钟更新，原有PCM乘法/输出流水线不变。
损耗使用读取后第1时钟的门控快照，和v7相同；即便松键发生在后续计算中途，也不会错用下一状态。
新音符触发与复位清空待写标志，避免旧样本在新的激励填充期间写回。

## 声音与延迟验证

冻结v7的`voice.v`为[`sim/reference/voice_v7.v`](../sim/reference/voice_v7.v)，只用于仿真，
不加入综合。对照同时驱动相同输入，检查每个PCM采样数值及valid所在的fabric时钟：

- 21个音高，每个5120次有效PCM比较；覆盖四种音色、再次触发、计算中途松键及复位。
- C4额外使用11时钟采样间隔5120次、实际1024时钟间隔513次比较。
- 合计113,153次有效PCM比较；帧间还比较弦输出、前值、静音状态和部分完整延迟线内容。
- 每次下一采样前检查反馈已完成。8、11及1024时钟间隔的测试均通过。
- `tb_pluck_tail`的9个长按/松键条件仍与v7/v6基准的结束采样数完全一致，并确认无高电平残留、可再次触发。
- `tb_web_audio_top`确认实际115200 UART到引擎的和弦、PCM、松键余音、自动演奏、STOP与PCM5102时钟。

上述为针对测试输入的逐位等价验证，不是覆盖所有可能输入的形式证明。
声部参数、固定点精度、舍入公式、激励种子、音高和增益均沿用v7，音频采样周期不变。
没有增加一个音频采样周期的等待；三路200 kHz触摸采集、HDMI与网页协议沿用现有实现。

## 构建与上板

```powershell
powershell -ExecutionPolicy Bypass -File sim/run_pluck_pipeline.ps1
& 'C:\Gowin\Gowin_V1.9.12.03_x64\IDE\bin\gw_sh.exe' build_pluck_pipeline_v8.tcl
```

上述为v8历史构建命令；当前各CLI入口输出v10，保留v9/v8/v7/v6/v5位流。复测v8请下载保留位流；重建旧版需还原对应历史源码。IDE输出名称仍保留工作区原有设置。

用SRAM Program下载v8，重新点一次网页“拨弦”，保持与v7相同音量。检查A（C4）长按和短按余音、
A/D/G和弦、重复拨弦；听感应与v7一致。同时确认HDMI热力图、九灯和外接PCM5102仍正常。
完整时序是否收敛以本版最终报告为准，原HDMI复位recovery问题需要单独核对。

## 最终结果与边界

Gowin全流程退出码0，普通数据setup/hold的TNS均为0：

| 指标 | v7 | v8 |
| --- | --- | --- |
| 普通数据最差setup余量 | +0.001 ns | +1.225 ns |
| 普通数据最差hold余量 | +0.181 ns | +0.181 ns |
| 音频域Fmax | 52.504 MHz | 56.108 MHz |
| 像素域Fmax | 85.622 MHz | 84.814 MHz |
| 寄存器 | 37,903 | 39,710 |
| Logic | 65,409 | 67,563 |
| BSRAM | 289/340 | 289/340 |
| DSP | 112/298 | 112/298 |

实际工作频率仍为音频域52.5 MHz、像素域75 MHz，没有提频；表中Fmax为报告给出的时序能力。
最小脉宽余量 +3.833 ns。原弦RAM读出直接反馈到RAM写入的长路径已由寄存器截断，
不再出现在最差25条普通setup路径中。当前最紧路径为音色控制寄存器到ADSR的span寄存器。
工程寄存器增加1807个、Logic增加2154，BSRAM及DSP用量保持一致。

**全时序仍未收敛**：原HDMI串行器RESET recovery仍有3个违规端点，报告包含6条负路径，
最差 −2.977 ns；PR1014输入时钟通用布线告警仍在。没有放宽时钟约束或用假路径掩盖反馈路径。
2026-10-18用户对本轮v8上板测试反馈“好 没有问题”。该反馈记录本轮使用未发现异常；未逐项记录全部硬件测试覆盖，也不代表已完成长时间压力测试或全时序收敛。

原始记录：[逐采样对照](validation/pluck-pipeline-v8/tb_pluck_pipeline_v8.log)、
[尾音](validation/pluck-pipeline-v8/tb_pluck_tail_v8.log)、
[UART到音频](validation/pluck-pipeline-v8/tb_web_audio_top_v8.log)、
[时序表](validation/pluck-pipeline-v8/sta-summary.txt)、
[布局资源](validation/pluck-pipeline-v8/pnr-summary.txt)、
[构建结束日志](validation/pluck-pipeline-v8/build-tail.txt)、
[仅v7到v8的声部改动](validation/pluck-pipeline-v8/voice-v7-to-v8.patch)。
