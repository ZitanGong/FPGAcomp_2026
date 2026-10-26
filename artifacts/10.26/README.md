# 10.26 最新烧录文件

下载本目录的 [`synth_natural35_v40.fs`](synth_natural35_v40.fs)，它是用户于 2026-10-26 16:22 在当前主工程生成的最新位流，大小 42,340,874 字节。
本次上传只收录现成输出，没有重新综合、布局布线或生成位流。

- 板卡：Tang Mega NEO Dock 138K，31005 底板。
- 器件：`GW5AST-LV138PG484AC1/I0`；顶层：`top_natural35_board`。
- 源码提交：`c38ec771c0b6985001e5b641bfb8779c413d95fb`，包含半音滑音、小房间混响、风琴揉弦及 HDMI 波形。
- SHA256：`f55b49116b07882a51bb44d958d8a802362eb9b07d4d704dd47f261cbde6908e`。
- 同批报告：`synth_natural35_v40.rpt.txt`、`synth_natural35_v40.tr`；校验及工程文件核对记录：`release.json`。

## 给队友的下载与烧录步骤

1. 在 GitHub 切换到 `10.26+半音、混响、揉弦（颤音）优化` 分支，进入 `artifacts/10.26/`，用 Download raw file 下载 `.fs` 文件；也可以直接下载整个分支 ZIP。
2. 板卡连接电源和 USB JTAG，打开 Gowin Programmer，扫描并选择对应器件。
3. 先选择 SRAM 下载操作（通常为 SRAM Program），将本目录 `.fs` 设为下载文件并执行。仅烧录不需要重新生成工程；断电后 SRAM 配置会丢失。
4. 下载完成后接好既有触控板和音频硬件。风琴揉弦需要在网页选择“风琴”并开启“四指连续表情”；混响上电默认关闭，可在网页开启。

如需自行构建，打开仓库根目录 `fpga_v40.gprj`。已核对其 97 个条目、64 个 ROM 及所有必需头文件、引脚/时序约束、`impl/fpga_v40_process_config.json` 均在仓库中。临时综合/布线数据库无需上传。

## 对应实现报告

Setup/Hold 违例端点均为 0；最差 Setup +0.011ns、Hold +0.181ns、Pulse +3.879ns。CLS 62059/69120，BSRAM 246/340，DSP 167/298。Setup 余量很小；以上为本批报告结果，未据此宣称实板演奏验收完成。
编译日志包含 HDMI 时钟普通布线提示 PR1014；报告随文件保存，便于队友复核。
仓库 `artifacts/v40/` 和 `artifacts/v32/` 是历史位流，当前请使用本目录文件。
