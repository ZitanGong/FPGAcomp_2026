# FPGA 蓝牙/串口控制台

在本目录运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\serve.ps1
```

Chrome/Edge 打开 `http://localhost:8123/`。Web Bluetooth / Web Serial 需要 localhost 或 HTTPS，不能直接双击 HTML。页面依赖 `board-layout.js` 和 `touch-piano-map.svg`，随本目录一起保留。

支持模拟、ATK-BLE02 蓝牙 BLE、串口三种模式。蓝牙/串口使用 115200 / 8N1，可控制音色、音量、选曲、播放/暂停/停止，并接收状态和音频活动柱。板上尚未实现的曲谱下发和演奏参数已在界面标注。

触摸钢琴需要选择钢琴并停止自动演奏。FPGA 的触摸采集、质心计算、音频合成和 HDMI 输出均独立于网页运行。HDMI 与网页的音频柱是活动可视化，不是 FFT 频谱。

网页热力图可接收外部 STM32 发出的文本：

```text
T,<seq>,108,<v0>,...,<v107>
```

各通道为 `clamp((baseline<<2)-filtered,0,255)`。STM32 固件不在此工程内；当前 FPGA UART 并不发送这份 108 通道触摸文本。没有该数据源时，网页热力图不会随 FPGA 实际触摸同步变化。布局文件来自真实电极多边形，按 `i` 字段关联采集槽号，不按 E 编号减一。

完整 UART 帧格式、服务 UUID、供电与接线见 [蓝牙说明](../docs/ble-link.md)，工程构建和音频接线见 [工程说明](../README.md)。
