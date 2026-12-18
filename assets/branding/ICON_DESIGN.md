# 煜莹 · 应用图标

`logo.png` 是用户提供的 2508 × 2508 透明底金色玫瑰原图，保留 12° 倾角和手写笔画。首页在图案下方铺一块酒红色圆角底（`#62283D`），图片按屏幕实际显示尺寸解码。

在 macOS 上，从 Flutter 工程根目录运行 `swift tool/export_icons.swift` 即可从原图导出图标。

- `app-icon.png` 是 1024 × 1024 的不透明主图。iOS 各尺寸取自 `AppIcon.appiconset/Contents.json`。
- Android 五档密度均包含传统图标和自适应前景。自适应前景将原图放入 108 dp 画布中央的 60 dp 区域，背景色由 `values/brand_icon_colors.xml` 指定。导出时逐像素检查可见笔画是否在直径 66 dp 的圆形安全区内。
- 三处展示都根据原图透明留白将图案向右偏移 0.7%、向上偏移 1.7%。
