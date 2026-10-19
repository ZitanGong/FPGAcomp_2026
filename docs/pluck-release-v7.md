# v7：延长拨弦松键余音

日期：2026-10-18。用户已确认v6不再突然截尾、长按能听出衰减；随后反馈短按松手余音仍偏短。
这版只减弱松键制音，保留原有自然衰减、音高、激励、增益和网页21键操作。

后续实机试听反馈：用户确认“确实余音长了一些”，并表示“我觉得挺合适了”。v7的余音参数
作为v8流水线优化的基准；本页保留v7构建快照，当前构建脚本已跟随v10。

## 下载与试听

下载文件：[`synth21_pluck_release_v7.fs`](../impl/pnr/synth21_pluck_release_v7.fs)。
构建完成时间2026-10-18 22:20，大小42,340,874字节，SHA-256：

```text
e62942c2c8d072e8c1f3028765d9cda2fe2f705c267ebb82b23d21121f6abfa0
```

对照文件：[`v6`](../impl/pnr/synth21_pluck_web_v6.fs)，SHA-256仍应为
`adcf6a0665191afbc8dee6c3d27e338e6b60914388afc0576407411df6929eb1`。

1. 松开所有网页琴键，用Gowin Programmer的SRAM Program下载v7。
2. 沿用现有网页及蓝牙接线。下载后重新点一次“拨弦”，停止自动演奏，音量与v6相同。
3. 先轻点A键（C4）约150 ms再松开，听松手后的余音是否足够长；再长按A约5秒确认自然衰减。
4. 对比Z（C3）、R（F5）、U（B5），最后用A/D/G和弦测试重复拨弦、独立松键和尾音重叠。

网页本轮没有新增控件，“余音长度”滑块仍未生效。键盘使用说明见[v6网页说明](pluck-web-v6.md)。
长按仍是激励一次后自然衰减，不会不断补充能量。用户已接受v7余音长度，模型时间仍不是实测可闻时长。
Esc和“释放琴键”仍只释放门控，声音会继续按新曲线衰减；需要立即止音可用网页静音按钮。

## 参数变化

`voice.v`新增编译期参数`KS_RELEASE_DROP`，默认1；设为2可复现v6松键策略。
松键后的损耗移位从`held_shift - 2`改为`held_shift - 1`，最低限制为2。
所以显式反馈损耗从长按值的4倍降为2倍，二点平均滤波器保持原样。以C4为例：

| 状态 | v6显式损耗 | v7显式损耗 |
| --- | --- | --- |
| 按住 | 1/256，每次反馈 | 1/256，每次反馈 |
| 松开 | 1/64，每次反馈 | 1/128，每次反馈 |

保持24位Q16.8内部状态与“整条弦峰值低于8 LSB、连续四轮才结束”的判定，防止恢复过零误截尾。
长按时的计算不依赖新参数；没有通过提高起音音量或添加混响延长尾音。

## 对照结果

时间按52.5 MHz / 1024 = 51269.53125 Hz换算，短按7690个采样（约150 ms）后松手：

| 音符 | v6松手后至清理 | v7松手后至清理 | v7总采样数 |
| --- | --- | --- | --- |
| D3 | 1.092 s | 2.015 s | 111012 |
| C4 | 1.200 s | 2.212 s | 121095 |
| B5 | 1.072 s | 2.028 s | 111690 |

21音整数模型的松手后至清理范围从约0.531～1.345 s变为0.987～2.374 s。
这些是衰减到清理门限的时间，**不是可闻时长或T60**；实际效果需在相同音箱音量下对比。

C4模型输出（混音前）的去直流50 ms窗口RMS也显示中段余音能量提高：触发后500 ms由
160.2升至345.9 LSB，1 s由13.4升至82.2 LSB；松键前50 ms均为2899.9 LSB。

验证内容：三个音区分别比较v6/v7释放、长按结束采样数与v6一致、结束时残留低于8 LSB、
再次触发正常；21音模型比较松键前的每个样本完全一致，松键后清理时间全部延长。
同时验证实际UART到顶层PCM的和弦、释放余音和PCM5102时钟。

复现：

```powershell
powershell -ExecutionPolicy Bypass -File sim/run_pluck_web.ps1 -ReleaseOnly
python tools/analyze_pluck_tail.py --release-drop 1 --out sim_out/pluck_analysis_v7
& 'C:\Gowin\Gowin_V1.9.12.03_x64\IDE\bin\gw_sh.exe' build_pluck_release_v7.tcl
```

模型同时生成C4的v6与v7释放WAV（同一固定增益，无分别归一化），仅用于预听，不是硬件录音。
构建校验和与最终时序见[验证摘要](validation/pluck-release-v7.json)。v6的既有HDMI复位时序
问题仍需按新报告核对，不能仅凭构建退出码声称全时序通过。

## 最终时序与交付边界

Gowin全流程退出码0。普通数据setup最差 +0.001 ns、hold +0.181 ns、最小脉宽余量
+3.833 ns，普通数据setup/hold的TNS均为0。音频域Fmax 52.504 MHz（要求52.500），
像素域Fmax 85.622 MHz（要求75.002）。**普通数据setup余量极窄**，最紧路径是F5声部的
弦状态RAM输出到反馈写入；通过检查不代表已有宽裕量。建议此版先作SRAM试听对照，后续
应继续整理弦反馈流水线。

全时序仍未收敛：3个HDMI串行器RESET recovery违规端点，6条负路径，最差 −2.937 ns；
PR1014输入时钟通用布线告警仍在。本轮未改HDMI复位结构。最终资源为Logic 65,409/138,240、
BSRAM 289/340、DSP 112/298。v6与v5位流的SHA-256均已核对保持一致。

本轮实际运行了两项RTL回归和21音模型对照；网页与协议没有改动，沿用v6验证结果。
用户后续已上板试听并接受v7的余音长度；HDMI/触摸/蓝牙的完整稳定性没有重新验证。

证据：[尾音RTL](validation/pluck-release-v7/tb_pluck_tail.log)、
[UART到音频RTL](validation/pluck-release-v7/tb_web_audio_top.log)、
[21音模型](validation/pluck-release-v7/pluck_tail.csv)、
[时序表](validation/pluck-release-v7/sta-summary.txt)、
[资源](validation/pluck-release-v7/pnr-summary.txt)、
[构建结束日志](validation/pluck-release-v7/build-tail.txt)。
