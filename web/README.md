# FPGA 合成器控制台（网页端）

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

## 触摸板热力图

串口和蓝牙模式下，除了 A5 二进制帧，页面还会识别以 `T,` 开头的**文本行**：

```
T,<seq>,<touch>,<oor>,<f0..f11>,<b0..b11>
```

这是 STM32 那边读 MPR121 打印的（工程在仓库同级的 `stm32/STM32_MPR121_595_USB`）。
12 个格子的位置不是排出来的，而是从
`ProPrj_fpga_2026-10-15.epro2` 的 PCB 铜箔坐标算出来的真实位置，
整菱形电极画成方块、半菱形电极画成三角形，所以按下去的时候格子位置和板子对得上。

![触摸板热力图](heatmap-preview.png)

日志里会有明确的诊断：第一行数据会打印原始内容，字段数不对会报错，
连上后 2.5 秒还没有数据会提示检查 COM 口。

## 帧格式

```
A5 | CMD | LEN | DATA(LEN 字节) | CRC8
```

CRC8 多项式 `0x07`，初值 `0x00`，覆盖 `CMD..DATA`。16 位字段小端。

下行命令与上行事件见页面右下角「协议草案」卡片，或见 `src/uart/` 里的 RTL（待实现）。
