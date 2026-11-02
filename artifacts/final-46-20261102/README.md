# 最终提交 FPGA 46 与 Android 1.12

本目录固定保存 2026-11-02 最终交付的 FPGA 证据。主分支源码已同步到 46；Android 单独修复为 1.12。没有在本次任务烧录实板，也没有把模拟器确认当成真实 BLE 成功。

## 下载

- [正式位流 TouchStudio-46.fs](TouchStudio-46.fs)
- [最终 Android 1.12](../../android/dist/xianyu-native-v1.12.apk)，版本号 53
- [原始合格 FPGA 工程与全部证据](FPGA-46-qualified-original.zip)：770 项文件的原始 46 归档，保存原综合/布线/仿真结果；里面的 Android 是当时的 1.11。最终安装请用上面的独立 1.12，最新源码以分支根目录为准。
- [时序报告](timing.tr) · [资源报告](resources.rpt.txt) · [FPGA 摘要](fpga-summary.json) · [实现记录](fpga-build-result.json)
- [最终对应关系检查](verification/final-audit.json) · [App 覆盖升级检查](verification/apk-upgrade.json)

FPGA 位流 SHA-256：

`02af03cc3f5f4f50fc18196195fd7163e8a865bce75be15ca08a27bee36e30e8`

原始 FPGA ZIP SHA-256：

`58fb8cb348fc5960c18c6a03571de29ab2dbd9da24526d95b627088e4a292b20`

APK 的实际哈希及全部文件清单见 [发布清单](release-manifest.json)。旧试用流 setup −0.229 ns 已被本目录零违规正式流替代，不在此提供试用流。

## 最终实现

目标 GW5AST-LV138PG484AC1/I0，音频 52.5 MHz、像素 75 MHz；P3/R0、复制开启、maxfan 25、clock order 0、split RAM 关闭、保持修正开启。Setup +0.036 ns、Hold +0.179 ns、脉宽 +3.833 ns，建立/保持违规均为 0。

Logic 114089，Register 60191，CLS 64391/69120，BSRAM 327/340，DSP 178.5/298。较 45 减少 2230 CLS、213 Logic、40 Register；没有通过降低时钟或放宽同步路径约束实现通过。

原始报告中的本机绝对路径表示当时构建来源，不要求克隆者拥有同名用户目录。原始 ZIP 内保存完整相对工程和校验清单。本分支的生产 HDL、约束、ROM、GUI 工程、综合 TCL 与网页均逐文件核对原始归档，字节保持一致；保留合格 HDL 中已有的空行空格，避免为了格式改变构建输入哈希。

## App 1.12

横竖屏演奏页都有“实时李萨如”按钮，保留大图观看和显示倍率。修复弹窗覆盖内嵌图形引用，关闭后停止刷新/订阅的问题；页面重建同时清理放大图，避免留下失去刷新的窗口。原有波形等待/过期提示和录音回传时暂停订阅的行为保留。

JVM 单元及 Android API 27 x86 模拟器完整回归通过，新增断言覆盖两种方向的入口、关闭弹窗后新采样显示和 0x59 续订，以及页面重建后大图清理。真实手机和板卡未在本轮测试。测试 APK 用替代传输和测试采样，测试代码不进入交付 APK。

构建与模拟器记录分别在 [build](../../android/dist/xianyu-native-build.json)、[verification](../../android/dist/xianyu-native-verification.json)。沿用用户已授权的原调试签名，核对 52→53 同证书；私钥不在仓库或归档中。

## 复核

在仓库根目录运行：

```powershell
python tools/audit_final_release.py
```

此检查不重新综合、不烧录板卡，只验证原始 ZIP 全部清单、正式位流、当前 FPGA/网页输入、APK 与其实际编译/测试输入、同签名升级及零违规报告之间的对应关系。

重新构建 FPGA 使用 `python tools/rebuild_touch_menu_release.py`；修改 HDL 后不能直接沿用本目录的通过结论。早期物理试验见 [physical-attempts.json](physical-attempts.json)，中止运行不计为完整布线失败。
