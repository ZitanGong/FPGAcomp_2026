# 可调混响位流（2026-10-27）

下载 [synth_natural35_reverb_controls_20261027.fs](synth_natural35_reverb_controls_20261027.fs)，按原流程烧录。外接 PCM5102、蓝牙和触摸板引脚保持原样。完整主工程为仓库根目录 `fpga_v40.gprj`，器件 GW5AST-LV138PG484AC1/I0、顶层 top_natural35_board、布局/布线 4/0、资源复制关闭。

刷新配套 [web/natural35.html](../../web/natural35.html) 后重新连接，先关闭短延迟，混响选择约 2.0 秒、标准阻尼、15%～25% 湿声，点击应用并等待实际回读。保留原音色包络。

本版通过功能仿真和完整物理时序；已上板试听：风琴混响明显，钢琴高混响量下有沙沙声，连续模式 ADSR 不生效；修复见 [REVERB_ORGAN_FIX.md](../../REVERB_ORGAN_FIX.md)。Setup +0.008 ns、Hold +0.181 ns、Pulse +3.879 ns，Setup/Hold 违规端点 0/0；余量较紧。CLS 61998/69120、BSRAM 246/340、DSP 166.5/298。

SHA-256：`3dff18745c55c17463c285af530228b9b1848cd5be154594c7b7357947f2d1fd`。

[功能、协议与回归说明](../../REVERB_CONTROLS.md)、[验证清单](validation.json)、[原始时序报告](synth_natural35_v40.tr)、[资源报告](synth_natural35_v40.rpt.txt)。`artifacts/10.26/` 的 f55b4911 版本保留为回退。
