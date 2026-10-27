# 混响精度／连续风琴 ADSR 修复位流

- 位流：`synth_natural35_reverb_precision_organ_adsr_20261027.fs`，SHA-256 前八位 `76978830`；完整摘要在同名 `.sha256` 文件。
- 独立目录完成综合、布局布线，全部构建输入与主工作区逐项核对。主工作区 `impl` 已同步。
- Setup / Hold / Pulse：+0.008 / +0.181 / +3.790 ns；Setup / Hold 违规端点 0 / 0。时序通过，余量紧。
- Logic 97626、FF 52363、CLS 61652、BSRAM 249、DSP 160.5。
- `build-result.json` 和原始 `.tr/.rpt.txt` 为本次物理结果；`validation/` 为本次功能回归。
- 尚未进行本轮实板试听；音频有效时刻 CE+34、引脚及约束保持不变。

修复原因、网页配套要求和试听步骤见 [REVERB_ORGAN_FIX.md](../../REVERB_ORGAN_FIX.md)。旧版 `3dff1874` 仍保存在 `../reverb-controls-20261026/` 供对比回退。
