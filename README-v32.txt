v32 — 四音色ADSR与共享变调优化（2026-10-24）

独立候选，未覆盖v31/v30/主目录，未烧录或推送。
网页：web/natural35.html。进入web目录运行：
powershell -ExecutionPolicy Bypass -File .\serve.ps1 -Port 8202
浏览器打开 http://localhost:8202/natural35.html
安卓：android/dist/natural35-v32-debug.apk，同包名同调试签名，版本号32。

功能
页面底部选择音色、关闭四指模式、设置ADSR、点击应用、等待板卡回读，
然后按住C4试听。正弦/风琴保留±200音分变调；钢琴/拨弦增加外层ADSR。
外层包络保留琴弦自然衰减，可软化起音、调低持续电平、约束释放，不能
延长已经衰减完的声音，也不修改击弦/阻尼物理模型。关闭后保持原音色。
没有开放钢琴/拨弦变调，没有修改四指连续模式通路，没有加入效果器。
实际使用需要v32固件协议5；旧v31协议4仍只开放正弦/风琴调参；
v30协议3只保留原演奏功能，新参数入口禁用。

优化
固定音高引擎用natural38_bend_bank替代38个重复变调乘法运算器。
控制速率计算38个完整精度FCW，再在采样边界整组提交，避免更新撕裂。
乘法符号、算术右移及精度不变。参数更新可能比原实现多等一个采样
边界（约19.5us，另有约1.5us计算），但PCM/valid通路没有新增帧延迟。
可写FCW通用实例保留原计算后备；生产顶层FCW_WRITABLE=0使用共享路径。
包络乘积先寄存到amp_wide再取幅度，利用原流水线空隙，prod/pcm/valid
时刻不变。实际DSP/CLS节省及setup改善必须以新布局布线报告为准。

验证证据
sim_out/v32-unit/result.json：3800组变调精确对照，四音色560个关闭调参
样本与v31一致，物理音色持续归零及钢琴持续/释放通过。
sim_out/controls-test/result.json：UART串行CRC/长度/范围/小端/协议5回读，
35000组ADSR参考对照，无frame overrun。
sim_out/natural35-v32/whole-result.json：四音色、35键、三种布局、实体滑动、
附加曲谱音、暂停/停止及1100帧音频输出回归通过。
sim_out/v32-unit/repro.json：重生成src/rom/constraints/web/build一致。
首次重生成发现重复add_file，生成器去重后复跑通过。
Node回归、独立无头Edge桌面/手机尺寸测试通过；APK签名v2/v3通过，
APK内网页与源文件一致。未测试安卓真机BLE、FPGA实板音质/模拟端延迟。
原song_player readmemh警告仍保留；旧测试日志部分标签写v31，但UART
断言已检查新版本5。旁路对照遵循实际首个CE前流水线稳定的复位节奏。

构建中
tools/build_natural35_v32.py 执行会话72818；不要重复启动或修改输入。
结果：sim_out/natural35-v32/build-result.json
位流若生成：impl/pnr/synth_natural35_v32.fs
需核对source_unchanged、fresh_bitstream、哈希及普通setup/hold/pulse；
FS存在不代表时序合格。未创建新的完成提醒。
对照基线v31：CLS63019/69120，BSRAM233/340，DSP220/298，setup -2.248ns。
