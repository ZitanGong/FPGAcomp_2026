# FPGA 合成器控制台（网页端）

## v40 网页更新（2026-10-28）

入口：启动 `serve.ps1` 后打开 **http://localhost:8123/natural35.html**。`index.html` 是历史页面，不是当前 v40 入口。

- 演奏、音色、曲谱、设备四页导航；点击顶部连接状态或「设备」连接板卡。
- 竖屏七列键盘，横屏收起顶部并使用侧边导航，35 键完整显示。
- 包络 A、D/S、R 使用独立时间刻度与 44 单位触摸命中区；拖动只修改草稿，点击应用才发送。
- 深色音游舞台、发光音符、判定线、连击、倒计时、暂停与结算；触屏七轨或 A/S/D/F/G/H/J，入门/标准与 50%–125% 速度。
- 五首曲谱与 Android v1.4 相同（`rhythm-library.json` 字节一致），含 One Last Kiss 和 Jacoo 的 Towards the Light。DAMIDAMI 仍缺 MIDI。本版未添加网页 MIDI 导入或实体琴评分。
- 每首支持蓝牙合成播放、暂停、继续、停止。浏览器按绝对时间发送 35 位门控，同音重奏提前 50ms 松键；声音在 FPGA 合成。需保持页面前台，断连/状态失效自动暂停。原板载 Normal No More 播放入口仍保留在设备页。
- 离线音游不发声；当前评分在浏览器完成，非 FPGA 本地判定。长条仅提示音长。曲目移调/黑键近似说明位于曲库「曲谱与播放说明」。

部署时复制整个 `web/` 目录，包括新增 `v40.css`、`v40.js`、`rhythm-core.js`、`rhythm-library.json`，不要只复制 HTML。无需 npm 安装或联网字体。使用 HTTPS 或 localhost；本机 SDK/APK 不受此次网页更新影响。

验证：`node web/rhythm-core.test.cjs`、`node web/effects-controls.test.cjs`、`node web/reverb-controls.test.cjs`。浏览器实际检查 360×800 音游、800×360 音游和完整 35 键布局，测试开始/暂停/继续及曲库读取；截图位于 `review/`。实板 BLE 与音频仍需硬件验证。

## 历史说明

当前主工程使用 `natural35.html`。2026-10-26 新增“小房间混响”面板，
收到新固件 0x88 状态帧后可开启混响及调整混响量；建议先用 25%。
需要连同 `reverb-controls.js` 一起使用，说明见 [混响接入](../REVERB.md)。
下方为各版本历史页面说明。

新增独立[v13原始触摸记录页面](touch-capture.html)：需下载对应诊断位流，保留完整baseline/filtered、有符号差值和芯片时间信息，支持缓存后逐帧导出与离线回放。它用于采集下一版分指算法的真实样本，尚未改变当前四点算法；步骤与协议见[记录说明](../docs/touch-capture-v13.md)。

单文件网页，用来通过蓝牙或串口控制板上的合成引擎。全部依赖内联，不联网也能用。

![控制台界面](preview.png)

## 启动

浏览器只在 `https` 或 `http://localhost` 下允许调用 Web Bluetooth / Web Serial，
直接双击 `index.html`（`file://`）会被浏览器拒绝，所以用自带的小服务器起一下：

```powershell
powershell -ExecutionPolicy Bypass -File .\serve.ps1
```

然后浏览器打开 `http://localhost:8123/`（Chrome 或 Edge）。

## 三种数据源

- **模拟**：不上板子，界面用假数据自己跑一圈，用来确认布局和交互。
- **蓝牙 BLE**：走 ATK-BLE02。模块默认 115200/8N1 串口透传。若模块用的服务 UUID
  不在默认列表里，把 UUID 填进「服务 UUID」输入框（支持 `FFE1` 简写和完整 128 位）。
- **串口**：USB 转 TTL 直连板上 UART。协议和蓝牙完全一样，可以先用它把协议调通。

## 触摸板热力图（全板 104 电极）

串口和蓝牙模式下，除了 A5 二进制帧，页面还会识别以 `T,` 开头的**文本行**：

```
T,<seq>,<n>,<v0>,...,<v(n-1)>        n = 108，值 0..255
T,<seq>,<touch>,<oor>,<f0..f11>,<b0..b11>    旧格式，12 通道（兼容保留）
```

新格式是 STM32 那边读 9 片 MPR121 打印的（工程在仓库同级的
`stm32/STM32_MPR121_595_USB`），值按芯片顺序排列，等于
`(baseline<<2) - filtered` 钳到 0..255。旧格式仍然认，会填到 U7 那 12 格。

格子不是排出来的：`board-layout.js` 是 `tools/epro_layout.py` 从
`ProPrj_fpga_2026-10-15.epro2` 的 PCB 铜箔直接生成的，每个电极都按自己的真实多边形
（整菱形或半菱形三角）绝对定位，所以拼出来没有缝、位置和板子一致。
注意这里 y 轴做过翻转，因为 EasyEDA 的 y 向下增长，直接用会上下颠倒。

所以这个页面是「一个 html + 一份生成的布局 js」，不是严格单文件；两份都在 `web/` 下，
一起拷走即可。

![触摸板热力图](heatmap-preview.png)

日志里会有明确的诊断：第一行数据会打印原始内容，字段数不对会报错，
连上后 2.5 秒还没有数据会提示检查 COM 口。

## 帧格式

```
A5 | CMD | LEN | DATA(LEN 字节) | CRC8
```

CRC8 多项式 `0x07`，初值 `0x00`，覆盖 `CMD..DATA`。16 位字段小端。

下行命令与上行事件见页面右下角「协议草案」卡片，或见 `src/uart/` 里的 RTL（待实现）。

## v11 触摸钢琴整合

开机默认钢琴；钢琴且停止自动演奏、网页无按键按下时，触摸最多使用四个动态音高声部。网页按键优先，释放后回到触摸，切换时先恢复 FCW 并空出一个音频采样门控。其他音色仍用网页21键，触摸坐标可视化一直保留。位置算法的问题与验证见[整合分析](../docs/touch-integration-v11.md)。

FPGA UART 仍不发送108通道的 `T,` 文本，网页热力图需要原STM32数据源；FPGA热力图和触点在HDMI显示。
