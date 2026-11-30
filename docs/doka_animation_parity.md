# Doka 1.3.20 动画 1:1 对照（PRIME v0.9.2）

依据：`analysis/doka/jadx_full/sources/com/ydgn/doka/`
（`ZoomDialView`、`CameraZoomController`、`TabBarView`、`CameraMaskView`、
`GradientBorderView`、`fragment_camera.xml`、`view_tab_bar.xml` 等）。

## 本轮已按源码参数落地

| 位置 | Doka 参数 | PRIME 实现 |
|---|---|---|
| 底部 Tab 滑块 | 310×52、#4D000000、30dp 圆角、1dp 50% 白边；滑块 #22FFFFFF、20dp、位移 300ms | `_buildTabBar`：同尺寸/同色/同 300ms `AnimatedPositioned` |
| 成片 Tab 缩略图 | 30dp、6dp 圆角、1dp 白边 | 有照片时显示最近成片 |
| 取景框比例切换 | 洞大小/圆角 300ms | `AnimatedContainer` 300ms + `easeOutCubic` |
| 渐变对齐边框 | 500ms、0.4～1、反向循环、AccelerateDecelerate | `DokaGradientHalo` 同参数 |
| 焦段拨盘淡入 | 200ms | `AnimatedOpacity` 200ms |
| 拨盘自动收起 | 3s | `_zoomDialTimer` 3s |
| 拨盘淡出 | 200ms 后才恢复胶囊 | `_closeZoomDial` 200ms 延迟 |
| 拨盘几何 | 圆心 `(w/2, 0.45h+w)`、半径 `w`、内圈 `w-0.35h` | 完全一致 |
| 拨盘刻度 | 0.1/0.2/0.5/1.0 步长 + 1/2/10 固定点 | 完全一致 |
| 拨盘角度 | log10 映射 ±35°，画布反向旋转 | 完全一致（修复了旧版“当前值不在红线”的旋转方向错误） |
| 拨盘拖动 | `angle -= dx / (0.8w)` 弧度，松手 6% 吸附 | 完全一致 |
| 拨盘线宽/字号 | 主 4px / 次 2px、数字 36px、当前值 60px、红线 5px #FF3B30 | 按 3x 折算为 dp |
| 焦段胶囊 | 40dp、#4D000000、20dp 圆角、2dp 内边距；选中 #33FFFFFF 椭圆；13sp | 完全一致（旧版为纯白胶囊+黑字，已改） |
| 选中胶囊文案 | 显示当前真实倍率（1.4x），非固定预设值 | `_currentZoomLabel` |
| 单倍率胶囊 | 36dp、#D9FFFFFF、18dp 圆角、12sp #333 bold | 一致 |
| AI 自动变焦 | `ValueAnimator 0→1`、1000ms、AccelerateDecelerate | `_animateZoomTo` 15 步 ≈ 990ms、`easeInOut` |
| 滤镜面板 | 展开 460ms、收起 220ms | `sheetAnimationStyle` |
| 滤镜详情 | 320/220ms | 同 |
| 调色盘 | 打开 280ms、关闭 180ms | 同 |
| 水平仪 | 水平变 #FFD76A | 新增 `DokaLevelGauge`，±0.8° 变黄 |
| 多景别 Beta 徽标 | 12dp 高、7sp、#E65E626A、6dp 圆角 | 已加 |
| AI 滤镜入口关闭角标 | 13dp 深色圆、9dp × | 已加，点掉推荐 |
| 主体框 | #FFD76A、2.5dp、18dp 角长、8 个可拖点 | `SubjectBoxEditor` |
| 曝光滑杆 | 22×154dp、0–100、默认 50 | `_ExposureBar` |
| 扫描/映射 Lottie | `lottie_scanning` / `lottie_mapping` | 同素材 |
| AI 滤镜三卡 | 100×60 容器、50dp 卡；侧卡 ±20dp / ±30° / 0.92 / alpha .54；旧卡 270ms 减速滑出，新卡 70ms 后 380ms 减速入场；更多钮 32dp，100ms 后 250ms 淡入、收起 250ms 滑出 | `AiQuickSwitchCards` 按同参数实现，挂在功能行滤镜位 |
| 三卡数据 | 服务端一次给主推 + 同风格两张 | `/v1/scan` 新增 `AiCameraFilters` 三条，客户端优先使用 |
| 实况照片 | 拍照带 1.5s 前后动态，系统相册存 Live Photo | 原生优先系统 Live Photo；1080p 预览下不可用时，用**预览帧编码 1.5s**（不加第三个采集输出，快门不会卡）再按照片+配对视频写相册；沙盒 `PRIME/LIVE` 留片段，成片页/相册显示“实况”并可全屏回放 |

## 还没 1:1 的项（按优先级）

| 项 | Doka 行为 | 现状 / 原因 |
|---|---|---|
| 三 Tab 常驻 | 相机 Fragment 不销毁，Tab 切换只换内容 | 现在是滑块 300ms + 推页，返回复位；需要重构为 IndexedStack 外壳 |
| 快门闪白 | `viewShutterFlash` 快速 alpha 闪白 | 有意不做全屏白闪（会盖住取景），保留声音+触感 |
| 实况照片（机型能力） | 不支持实况的机型自动降级为静帧 | 原生会判断 `isLivePhotoCaptureSupported`，不支持时只拍静帧 |
| RAW/DNG | `save_raw` 开关 + 多帧管线 | 依赖原生 DNG 输出，未接 |
| 微信分享气泡 | 好友/朋友圈/其他三气泡 | 现在走系统分享面板 |
| 安全环境拦截 | 5s 倒计时、签名/root/代理检测 | 未做（服务端开关 + 客户端检测） |
| 厂商 Camera2 扩展 | Auto/Bokeh/HDR/Night/美颜 | iOS 端无对应 API，按机型能力裁剪 |
