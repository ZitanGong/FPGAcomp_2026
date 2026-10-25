# v40 克隆后验证

本流程只验证随附 v40 源码，不修改 RTL、ROM、引脚或时序约束，不启动综合或烧录。
v40 仍是未通过普通 setup 的研究版；仿真通过不能替代时序或上板验收。

## 工具

- Python 3.9 或以上（标准库，无 pip 依赖）。
- Icarus Verilog 12.0：iverilog 和 vvp。
- Gowin V1.9.12.03 的原版 GW5A 仿真库 simlib/gw5a/prim_sim.v。
- Git：用于记录被测提交。物理构建另需上述 Gowin 的 gw_sh。
- Node.js 18 或以上：下述独立网页协议测试。

工具解析由 tools/toolchain.py 统一处理。优先使用 IVERILOG、VVP、
GW_SH 环境变量指定各自可执行文件，或 IVERILOG_BIN 指定 Icarus bin；
未指定时查找 PATH。GOWIN_HOME 指向安装中的 IDE 目录。
GOWIN_PRIM 可单独指定原版 prim_sim.v；未指定时从 GOWIN_HOME 或
PATH 中 gw_sh 的安装目录查找。不会回退到作者个人目录。
厂商库需自行安装，仓库不再分发整套厂商库。

PowerShell 示例（替换为本机实际安装位置，仅当前进程生效）：

```powershell
git clone --branch v40-short-delay-research https://github.com/ZitanGong/FPGAcomp_2026.git
cd FPGAcomp_2026
$env:IVERILOG_BIN = 'E:/tools/iverilog/bin'
$env:GOWIN_HOME = 'E:/tools/Gowin/IDE'
python -X utf8 tools/validate_v40.py
```

若工具已在 PATH，只需设置 GOWIN_PRIM 或让脚本找到 gw_sh。
缺失工具会直接报错，不使用未经验证的替代模型。
运行日志和机器可读汇总输出到 sim_out/validation-v40/。
不需要相邻 v38/v39 工程，不要复制旧 sim_out 缓存。

## 当前有效顺序

统一入口依次执行以下命令，失败立即停止：

```text
python tools/check_gui_project.py
python tools/fast_lut_sim.py
python tools/fast_natural35_config.py
python tools/fast_natural38_config.py
python tools/check_label_retime.py
python tools/check_display_v39.py
python tools/check_piano_retime40.py
python tools/check_piano_retime40.py --reset
python tools/check_whole_v31.py --whole
python tools/check_fx_ble.py
python tools/check_fx_enabled.py --uart
```

前三种模型验证覆盖原版厂商 LUT 的 0/1/X/Z 输入，以及两个配置 ROM
的全部地址、复位和使能；模型仅用于加速仿真，不进入综合。
显示检查包含标签逐周期等价、84 格布局、下游管线结构及旧输入清单核对。
钢琴比较全部 42 调度槽（含填充槽），覆盖动态控制、复位及 1024 周期截止。
整机检查四音色、UART、旁路 PCM 和 DAC 串行输出；最后两项检查效果器
协议及 UART 实际驱动短延迟的整数参考结果。
整机乐谱段强制调度器输出门控，只验证乐谱声部至 DAC 的路由；
本次不重验完整乐谱事件表或真实触摸输入。日志保留厂商模型警告和
旧 song_player 的 readmemh 参数警告，不将这些未覆盖项描述为通过。

配套网页协议测试另运行 `node web/effects-controls.test.cjs`，
检查参数边界、小端编码、CRC、分片帧及请求值/实际值区别。
它不启动浏览器，也不能代替网页和 Android 真机联调。

check_whole_v31.py 和 check_display_v39.py 保留历史文件名，但以上调用
验证的是当前 v40。其余未列出的 check/build/generate/update/integrate
脚本属于历史研究工具，不是当前验证流程；部分依赖旧版本或会生成源码，
不要批量运行 tools 下所有脚本。check_fx_enabled.py 不带 --uart 的强制
控制实验不能代替协议验证。此流程不重新构建 Android 或验证实板 BLE。

## 参考文件与构建

tests/references/ 仅保存测试使用的 v38 显示、v39 钢琴、v39 TCL 和原输入
清单，sha256.json 固定其字节哈希。参考 TCL 不执行。
原始历史报告里的路径仅是溯源信息，当前脚本不按这些路径读取文件。
每轮当前验证前后核对 artifacts/v40/build-result.json 的全部输入哈希。

独立物理构建（不属于上述回归，需要另行等待完整综合布线）：

```powershell
$env:GW_SH = 'E:/tools/Gowin/IDE/bin/gw_sh.exe'
python tools/build_v40.py
```

新生成 FS 仍须单独核对普通 setup/hold/pulse 和 qualified。
历史 artifacts/v40/validation/ 保留原始结果。本次验证环境先行发布：
全新克隆已通过 GUI/输入哈希、LUT、两组配置 ROM、标签、显示及两组
钢琴测试；整机和后续效果器回归尚待最终结果，不能视为全流程通过。
配套网页协议测试已通过。完整复跑证据待完成后另行上传至
artifacts/v40/validation-portable/，以其中 tested_commit 标识被测代码。
