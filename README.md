# ScreenRecorder

A lightweight macOS screen recorder with webcam overlay, built with Swift and ScreenCaptureKit.

## Features

- 60fps screen capture at Retina resolution (HEVC)
- System audio and microphone recording (AAC 48kHz)
- Circular webcam overlay (floating, always-on-top)
- Simple start/stop UI

## Requirements

- macOS 15+
- Xcode / Swift 6 toolchain
- Python 3 with Pillow (for icon generation only)

## Build

```bash
./build-app.sh
```

This builds a release binary, generates the app icon, creates a `.app` bundle in `build/`, and code signs it.

## Permissions

The app will prompt for:
- **Screen Recording** — to capture your display
- **Camera** — for the webcam overlay
- **Microphone** — to record your voice
