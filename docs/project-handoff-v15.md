# v15工程交接：当前位置识别基线

2026-10-20，交付分支`10.19映射`。用户已实板试用并认可识别体验，固定当前版本，暂不继续调整算法。此次整理没有重新生成位流，原先验证通过的声音、原三排布局及接线保持当前实现。

## 先用哪个文件

- 下载：`impl/pnr/synth21_touch_patches_v15.fs`，SRAM Program，器件GW5AST-138B。
- 大小：42,340,874字节；SHA-256：`0f291dfee66622efc61dc9ece4f95a8c12654a5aba28a5df41994784db412b0d`。
- 上电保持空载，等待右上校准小灯变绿。左上为热力图，右上为最多十条轨迹及原三排音区，下半保留音频活动柱。
- 本版触摸只做位置可视化；声音仍可由`web/`原蓝牙网页21键或自动演奏触发。
- [用户实板反馈](validation/touch-patches-v15/hardware-feedback.json)是整体使用认可，没有逐项六指极限或毫米精度测量记录。

## 源码入口和构建

| 路径 | 用途 |
|---|---|
| `build_touch_patches_v15.tcl` | v15独立构建入口；不要将旧默认顶层误当成v15 |
| `build_touch_patches_v15_syn.tcl` | 同一配置，只运行综合 |
| `src/top_touch_patches.v` | v15顶层包装，启用`TOUCH_PATCH=1` |
| `src/top.v` | 共用音频、蓝牙、采集及HDMI连接 |
| `src/touch/touch_patch_input.v` | 初始空载校准、归一化、提交快照和失效释放 |
| `src/touch/touch_patch_detector.v`、`touch_patch_cover.v` | 真实几何局部组合、重叠区域与整数动态规划 |
| `src/touch/touch_patch_tracks.v` | 共享电极分配、十槽轨迹、坐标及同键所有权 |
| `src/touch/touch_patch_frontend.v` | 串接完整处理链路 |
| `src/touch/touch_patch_tables.vh` | 生成后的209种电极组合表 |
| `src/hdmi/touch_xy_view.v`、`rom/touch_grid10.hex` | 十轨迹显示及原三排背景 |
| `src/synth/`、`src/audio/` | 保留的多音色引擎及PCM5102输出 |
| `sim/tb_touch_patch_*.sv`、`tools/check_touch_patch_*.py` | RTL、真实记录和综合网表回放检查 |

安装Gowin V1.9.12.03后，从仓库根目录运行：

```powershell
& 'C:\Gowin\Gowin_V1.9.12.03_x64\IDE\bin\gw_sh.exe' build_touch_patches_v15.tcl
```

此入口选择正确源码、顶层及约束，但自动布局可能与交付位流不同；不能直接沿用本版时序结论。本次交付实际使用独立物理策略`place=4, route=0, timing_driven=1`。复现该流程，先创建新的冻结清单，运行仅综合入口，再运行：

```powershell
python tools/freeze_touch_patch_build.py
& 'C:\Gowin\Gowin_V1.9.12.03_x64\IDE\bin\gw_sh.exe' build_touch_patches_v15_syn.tcl
python tools/build_touch_patch_pnr.py --place 4 --route 0 --export
```

`sim_out/`已有清单时冻结工具会拒绝覆盖。开始新的源码构建应先归档已有结果。`impl/fpga_project1_process_config.json`是旧GUI过程配置，不是本版构建入口；本次保留本机已有修改，不将其上传。

## 验证记录与文件分工

- 当前构建清单：`docs/validation/touch-patches-v15.json`；含源码、30份输入记录与位流哈希，资源和时序结果。
- 构建时原始清单：`docs/validation/touch-patches-v15/reference-p4r0.json`；其中未上板状态属于构建时快照，后续实板反馈另行记录。
- `docs/validation/touch-patches-v15/build-inputs.json`和`build-inputs.zip`保存本次构建的93个输入文件及原始字节。Git可能转换文本换行；需要核对原始字节哈希时，将ZIP解压到另一个空目录。ZIP不包含原始采集、综合网表、工具安装或整个Git历史。
- 原始30份采集JSON保留本地`test/`，不上传。异机实测回放需另行取得这些文件，按清单核对；没有数据不能视作通过。分析依赖见`tools/requirements-touch-analysis.txt`，Icarus和Gowin路径按本机设置调整。
- 实际检查结果和时序摘要保存在`docs/validation/`；`sim_out/`、编译缓存、隔离实验工程不上传。
- `tools/probe_*.py`、`tools/gen_folded_timbres.py`、`tools/synth_touch_grid_tiles_probe.py`及`tools/check_touch_actual_wave_roms.py`包含开发或资源压缩试验工具，**不会由v15构建入口自动启用**。对应试验报告仅供后续优化参考，未替换本版HDL、ROM或位流。

## 已知边界及后续接口

当前BSRAM 331/340，CLS 63586/69120；setup 0.000ns、hold +0.125ns，既有HDMI复位recovery最差−2.799ns，未实现完整时序闭合。存储压缩试验虽能释放BSRAM，但setup −0.646ns，未合入。

十条轨迹是槽位容量，单个重叠区域最多12个活跃电极；区域超限会报错并释放触点。用户认可当前使用效果不等于所有密集六指、交叉身份及十指动作均已验证。相对接触强度也不是物理测力。

后续接音频从`touch_patch_frontend`的`owners/notes`接入：同键合并，最后一指离开才松键；将逻辑C3→B5索引转换为引擎旧声部顺序。转换表和滑音注意事项见[算法说明](touch-patches-v15.md)。本版这些音符/强度输出未连接音频，在整机网表中会被优化掉，接通后须重新综合、回归和检查时序。
