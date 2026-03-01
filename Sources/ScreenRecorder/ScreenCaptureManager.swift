import ScreenCaptureKit
import AVFoundation

/// Delegate protocol for receiving screen capture output
protocol ScreenCaptureDelegate: AnyObject, Sendable {
    func screenCaptureManager(_ manager: ScreenCaptureManager, didOutputVideoSampleBuffer sampleBuffer: CMSampleBuffer)
    func screenCaptureManager(_ manager: ScreenCaptureManager, didOutputSystemAudioSampleBuffer sampleBuffer: CMSampleBuffer)
    func screenCaptureManager(_ manager: ScreenCaptureManager, didOutputMicAudioSampleBuffer sampleBuffer: CMSampleBuffer)
}

final class ScreenCaptureManager: NSObject, @unchecked Sendable {
    private var stream: SCStream?
    private var streamOutput: StreamOutput?
    weak var delegate: ScreenCaptureDelegate?
    private let targetFPS: Int32 = 60

    /// The pixel dimensions of the captured display
    private(set) var captureWidth: Int = 0
    private(set) var captureHeight: Int = 0

    func startCapture() async throws {
        let availableContent = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)

        guard let display = availableContent.displays.first else {
            throw ScreenCaptureError.noDisplay
        }

        captureWidth = display.width * 2   // Retina 2x
        captureHeight = display.height * 2

        let filter = SCContentFilter(display: display, excludingWindows: [])

        let config = SCStreamConfiguration()
        config.width = captureWidth
        config.height = captureHeight
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.minimumFrameInterval = CMTime(value: 1, timescale: targetFPS)
        config.queueDepth = 8
        config.showsCursor = true
        config.capturesAudio = true
        config.sampleRate = 48000
        config.channelCount = 2
        config.captureMicrophone = true
        let builtInMic = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone],
            mediaType: .audio,
            position: .unspecified
        ).devices.first
        config.microphoneCaptureDeviceID = builtInMic?.uniqueID

        let stream = SCStream(filter: filter, configuration: config, delegate: nil)

        let output = StreamOutput(manager: self, delegate: delegate)
        try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: .global(qos: .userInteractive))
        try stream.addStreamOutput(output, type: .audio, sampleHandlerQueue: .global(qos: .userInteractive))
        try stream.addStreamOutput(output, type: .microphone, sampleHandlerQueue: .global(qos: .userInteractive))

        try await stream.startCapture()

        self.stream = stream
        self.streamOutput = output
    }

    func stopCapture() async throws {
        guard let stream else { return }
        try await stream.stopCapture()
        self.stream = nil
        self.streamOutput = nil
    }
}

// MARK: - Stream Output Handler

private final class StreamOutput: NSObject, SCStreamOutput, @unchecked Sendable {
    weak var delegate: ScreenCaptureDelegate?
    let manager: ScreenCaptureManager

    init(manager: ScreenCaptureManager, delegate: ScreenCaptureDelegate?) {
        self.manager = manager
        self.delegate = delegate
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sampleBuffer.isValid else { return }

        switch type {
        case .screen:
            delegate?.screenCaptureManager(manager, didOutputVideoSampleBuffer: sampleBuffer)
        case .audio:
            delegate?.screenCaptureManager(manager, didOutputSystemAudioSampleBuffer: sampleBuffer)
        case .microphone:
            delegate?.screenCaptureManager(manager, didOutputMicAudioSampleBuffer: sampleBuffer)
        @unknown default:
            break
        }
    }
}

// MARK: - Errors

enum ScreenCaptureError: Error, LocalizedError {
    case noDisplay
    case permissionDenied

    var errorDescription: String? {
        switch self {
        case .noDisplay:
            return "No display found for screen capture."
        case .permissionDenied:
            return "Screen recording permission was denied."
        }
    }
}
