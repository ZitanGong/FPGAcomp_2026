# v16 新接线构建记录（2026-10-21）

[下载位流](../../../impl/pnr/synth21_touch_performance_v16_pins_20261021.fs)，41,852,330字节。尚未下载到实板验证。本次仅变更引脚，复用原v16已验证的综合网表重新布局布线；音频引擎、触摸算法、蓝牙协议、采集频率和时钟约束均未修改。

| 信号 | FPGA 球位 | 底板接口 |
| --- | --- | --- |
| SCL1 / touch_scl[0] | T18 | PMOD0 J9-6 |
| SDA1 / touch_sda[0] | P16 | PMOD0 J9-7 |
| SCL2 / touch_scl[1] | T21 | PMOD0 J9-9 |
| SDA2 / touch_sda[1] | U21 | PMOD0 J9-10 |
| SCL3 / touch_scl[2] | R19 | PMOD0 J9-12 |
| SDA3 / touch_sda[2] | Y21 | PMOD1 J8-11 |
| dbg_err | P19 | PMOD0 J9-11 |

实际PnR引脚表的全部34个物理引脚已与CST核对，无重复分配；触摸总线保持LVCMOS33、双向和上拉属性。Y21对应PMOD1_IO0，即J8-11，已交叉核对31005底板原理图第7、19页。构建继续启用CPU/SSPI as GPIO并保留JTAG。电源、地、PCM5102和蓝牙接线见[接线说明](../../../README.md#接线)。

普通数据setup **+0.015ns**、hold **+0.181ns**、最小脉宽余量 **+3.833ns**；四个时钟的setup/hold数据TNS和违规端点均为零。既有HDMI复位recovery最差 **-3.626ns**，PR1014通用时钟布线警告仍存在，**完整时序未闭合**。原接线版对应值为setup +0.023ns、hold +0.181ns、recovery -3.319ns；此次换脚没有解决既有复位问题，普通数据setup余量仍很小。

| 资源 | 已用/总量 | 占用 |
| --- | --- | --- |
| Logic | 87426/138240 | 63.2% |
| Register | 52607/139095 | 37.8% |
| BSRAM | 244/340 | 71.8% |
| DSP | 140/298 | 47.0% |
| CLS | 60442/69120 | 87.4% |

工具Gowin V1.9.12.03，器件GW5AST-LV138PG484AC1/I0，place_option=3、route_option=0、timing_driven=1；本轮布局布线与位流生成耗时约21分36秒。时钟保持50MHz、75.002MHz、374.995MHz、52.5MHz。逻辑综合网表SHA-256仍为`d722e37971256bdbb7a7d2a5a46ddd5a01f2e7f7a138f4f82620bd7c8f34676b`，与原v16完全相同。原v16的RTL与网表验证证据沿用，未重跑无逻辑修改的回归，也未声称新增端到端延迟或硬件试听验证。

新位流SHA-256：`bf05a17a99e310f6a186d5edab8d8145db8d2474fb08604760d9992ac33504bc`。

原接线位流`synth21_touch_performance_v16.fs`及其历史报告未覆盖；原位流SHA-256仍为`1b790309da79d23b256232281026689f7be0245b7228c1612a4fc4e4e5125b3c`。其余历史`.fs`也未改动。

证据：[核验清单](verified-result.json)、[构建输入](build-inputs.json)、[构建结果](build-result.json)、[时序摘要](sta-summary.txt)、[资源摘要](pnr-summary.txt)、[实际引脚表](pinout.txt)、[工具日志](gowin-pnr.log)、[物理构建Tcl](physical.tcl)。三个约束文件及本轮编译/核验脚本均按原始字节归档在本目录中；脚本中的隔离工作目录为本机构建路径，重新运行须按实际目录调整，不能直接把本目录当作工程根目录。

上板：断电后按新表换线，用Gowin Programmer的SRAM Program下载新文件，空载等待九颗芯片和校准状态灯变绿；再检查三路触摸区域、邻音双指、六指和弦、PCM5102发声与蓝牙切音色。不要将旧接线位流与新接线混用。
