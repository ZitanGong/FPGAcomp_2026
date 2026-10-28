# 音准／钢琴拨弦逐半音候选：时序未通过

`pitch-semitones-NOT-TIMING-QUALIFIED.fs` 已布通，但不是时序合格版本。
普通 Setup -0.233 ns、Hold +0.181 ns、Pulse +3.866 ns；43 个 Setup 违规端点。
CLS 62536、BSRAM 280、DSP 164.5。
FS SHA256：`956a1a28a09ac255e4cea58e35229f510673d001e1809dcce6eb062fca22e12e`。

`build-result.json` 保存输入 SHA256、构建完成状态及普通时序判定。
`.tr`、`.rpt.txt` 和构建日志是原始工具报告。
`test-*.json` 是六组仿真记录；`validation-summary.json` 的原始 `sim_out/` 路径仅为当时实验位置，本目录已附上对应结果，不需要那些外部目录即可阅读。
原始报告中的开发机路径为溯源数据，不是克隆后的运行配置。
未烧录、未上板验证音准。可重跑命令见仓库根目录 `PITCH-FIX-20261027.md`。
