# 图片索引与来源

这里收录仓库中已有网页/HDMI 图和本轮 Android 1.12 模拟器回归生成的截图。它们适合说明界面、作为技术文档配图素材；**没有把任何图片标成实板照片**。拍参赛视频和模板第三部分时还需队伍补真机/整机素材。

| 图片 | 版本与采集方式 | 可说明什么 |
|---|---|---|
| [App 演奏页](images/android/01-performance-offline.png) | Android 1.12，API 27 模拟器，离线状态 | 恢复后的显式“实时李萨如”入口、布局选择 |
| [App 音色](images/android/02-instruments.png) | Android 1.12 模拟器 | 四音色选择 |
| [App 包络](images/android/03-envelope.png) | Android 1.12 模拟器 | ADSR 图形与滑杆 |
| [App 效果](images/android/04-effects.png) | Android 1.12 模拟器 | 延迟与混响控制 |
| [App 曲库](images/android/05-scores.png) | Android 1.12 模拟器 | 曲谱列表 |
| [App 键位互换](images/android/09-key-swap.png) | Android 1.12 模拟器，实际测试触摸操作 | 自定义键位草稿 |
| [App 在线库](images/android/10-offline-library.png) | Android 1.12 模拟器 | 目录与来源 |
| [App 音域适配](images/android/11-offline-adaptation.png) | Android 1.12 模拟器 | 适配选项/能力保护 |
| [App 上传确认](images/android/12-offline-upload-confirmed.png) | Android 1.12 模拟器，测试注入板卡回包 | 客户端收到确认后的状态，不证明真实 BLE 上传 |
| [App 实时相图](images/android/13-live-pcm-test-fixture.png) | Android 1.12 模拟器，测试采样 | 实时绘图布局/组帧展示 |
| [App 放大相图](images/android/15-large-lissajous-test-fixture.png) | Android 1.12 模拟器，测试采样 | 大图占比及返回入口，不是真实板卡声音 |
| [App 录音回传](images/android/16-recording-returned-test-fixture.png) | Android 1.12 模拟器，测试录音/回包 | 本地 WAV、试听和导出状态 |
| [App 离线录音缓存](images/android/17-recording-offline-cache.png) | Android 1.12 模拟器 | 断连后已保存的录音仍可访问 |
| [网页整体界面](images/web-studio-desktop.png) | 较早 Touch Studio 视觉归档，图中明确为模拟预览 | 设计演进；其中旧按钮文案不是最终功能规格 |
| [网页放大相图](images/web-live-test-fixture.png) | 45 客户端回归图，46 网页源保持一致，测试采样 | 当前大图模式 |
| [网页录音](images/web-recording-test-fixture.png) | 45 客户端回归图，46 网页源保持一致，测试数据 | 当前录音控件 |
| [HDMI 完整 5×7](images/hdmi-composite-5x7.png) | 46 生产 RGB 合成路径仿真，PLL/TMDS 输出串行器用测试替代 | 相图、键盘、波形和下方完整频谱；不是显示器实拍 |
| [HDMI 命名音色](images/hdmi-timbre.png) | 生产菜单渲染路径 RTL 仿真 | 字格对齐与触摸光标 |
| [HDMI 脱机练习](images/hdmi-practice.png) | 生产菜单渲染路径 RTL 仿真 | 节拍、目标/实按和判定显示 |

完整 19 张本轮 App 截图位于 [images/android](images/android/)。原验证记录还保存截图哈希；最终验证索引见 [交付记录](../artifacts/final-46-20261102/README.md)。

## App 1.12

演奏页入口（模拟器、离线浏览）：

<img src="images/android/01-performance-offline.png" width="320" alt="Android 1.12 演奏页，可见实时李萨如入口">

放大模式（模拟器、测试注入采样，不代表实板音频）：

<img src="images/android/15-large-lissajous-test-fixture.png" width="320" alt="模拟器中放大的李萨如测试轨迹">

## HDMI 46

完整生产合成路径的仿真画面。下方频谱区域与左上相图不再重叠：

![HDMI 46 合成仿真](images/hdmi-composite-5x7.png)

## 网页

当前放大图形模式的既有测试截图，波形为测试数据：

![网页放大图形测试](images/web-live-test-fixture.png)

用于技术文档时，图注应保留“模拟器”“测试注入”或“RTL 仿真”等来源信息。实际连接成功、声学指标和实体 HDMI 工作应另配实物证据。
