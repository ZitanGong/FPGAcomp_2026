# v32 — 四音色 ADSR / 共享变调候选

这是 2026-10-24 的独立 v32 源码快照分支，不覆盖原有开发分支，不包含 v33 网页修复或效果器。

**位流已生成，但普通 setup 时序失败，不是稳定发布版本，未进行上板验收。**

| 项目 | 实际结果 |
|---|---|
| CLS | 63466 / 69120 |
| BSRAM | 233 / 340 |
| DSP | 162 / 298 |
| Setup | -4.724 ns，失败 |
| Hold | +0.181 ns |
| Pulse | +3.879 ns |

## 内容

- 四种音色均支持实验 ADSR；钢琴/拨弦为外层包络，不延长自然衰减已消失的声音。
- 正弦/风琴支持实时变调；共享 38 音高变调计算，保留原 PCM 输出调度。
- 网页入口 `web/natural35.html`，协议 5；安卓安装包和未合格位流在 `artifacts/v32/`。
- `artifacts/v32/build-result.json` 保存原构建输入哈希和结果，报告保留原本地路径用于溯源。
- 未上传临时综合文件、缓存、Android 私有签名密钥。APK 是原有调试签名成品。

## 构建

在项目根目录运行 Gowin `gw_sh.exe build_natural35.tcl`，所需 HDL/ROM/约束均包含。
或调整 `tools/build_natural35.py` 内工具安装路径，再执行 `python tools/build_natural35_v32.py`。
不要重新生成源码后假设仍与此位流匹配；历史生成和回归脚本含本机相邻 v31/v29 参考目录依赖。
独立源码快照可以直接构建，但这些跨版本对照脚本需补齐参考目录才能重跑。

网页在 web 目录执行 `powershell -ExecutionPolicy Bypass -File .\serve.ps1 -Port 8202`，
浏览器打开 `http://localhost:8202/natural35.html`。
原 `README-v32.txt` 保留构建启动时记录，最终结果以本文件及 build-result 为准。

位流 SHA256：`dd65ee8594a593087eaeb514df600a25ecc3beaa2e8581962dad4b301d41179a`。
