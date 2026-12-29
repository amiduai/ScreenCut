# ScreenCut — Native macOS Screen Recorder & Auto-Zoom Editor

**ScreenCut** is a lightweight, native macOS screen recorder and timeline editor built with **SwiftUI, ScreenCaptureKit, AVFoundation, and Metal GPU compositing**.

中文简介：原生 macOS 录屏与自动缩放剪辑工具，基于 SwiftPM + Metal GPU 合成管线构建，支持录屏采集、时间线裁剪、自动缩放关键帧、圆角阴影画布合成与 SRT 字幕导出。

## Features

- **Native macOS Capture (`ScreenCutCapture`)**: Low-overhead screen & audio capture powered by `ScreenCaptureKit`.
- **Timeline & Motion Core (`ScreenCutCore`)**: Non-destructive slice time mapping (`TimeMap`), automatic zoom window scheduling (`ZoomSchedule`), motion tracks (`MotionTrack`), and SRT subtitle alignment (`SubtitleSRT`).
- **Metal GPU Rendering (`ScreenCutRender`)**: Hardware-accelerated compositor (`MetalCompositor`), composition builder (`CompositionBuilder`), and video exporter (`Exporter`).
- **Standalone SwiftUI App (`ScreenCutApp`)**: Clean desktop studio UI with real-time preview and one-click `.app` bundling (`app/scripts/bundle-app.sh`).

## Quick Start

### Option 1: Download Prebuilt macOS App
1. Download `ScreenCut-v1.0.0-macos.zip` from [Releases](https://github.com/amiduai/ScreenCut/releases/latest).
2. Unzip and drag `ScreenCut.app` into `/Applications`.
3. First launch (ad-hoc signed open-source build):
   ```bash
   xattr -cr /Applications/ScreenCut.app
   ```

### Option 2: Build & Test from Source (macOS 14+, Swift 5.9+)
```bash
cd app
swift test
./scripts/bundle-app.sh
```

## Project Structure

```text
app/
├── Package.swift
├── Resources/              # AppIcon assets
├── Sources/
│   ├── ScreenCutCore/      # TimeMap, ZoomSchedule, MotionTrack, SubtitleSRT, ProjectModels
│   ├── ScreenCutCapture/   # CaptureEngine (ScreenCaptureKit)
│   ├── ScreenCutRender/    # MetalCompositor, CompositionBuilder, Exporter
│   └── ScreenCutApp/       # SwiftUI Studio UI & ViewModel
├── Tests/
│   └── ScreenCutCoreTests/ # Core timeline & zoom unit tests
└── scripts/
    └── bundle-app.sh       # Packages ScreenCut.app
```

## License

MIT © [amiduai](https://github.com/amiduai)
