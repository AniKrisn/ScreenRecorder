@preconcurrency import AVFoundation
@preconcurrency import CoreMedia
@preconcurrency import CoreVideo
import ScreenCaptureKit
import SwiftUI

@MainActor
final class RecordingCoordinator: ObservableObject {
    @Published var isRecording = false
    @Published var recordingDuration: TimeInterval = 0
    @Published var errorMessage: String?

    private var screenCaptureManager = ScreenCaptureManager()
    private let webcamCaptureManager = WebcamCaptureManager()
    private let webcamPreview = WebcamPreviewWindow()
    private var writerBridge: WriterBridge?
    private var writer: RecordingWriter?
    private var timer: Timer?
    private var tempFileURL: URL?

    func startRecording() async {
        guard !isRecording else { return }
        errorMessage = nil

        do {
            let bridge = WriterBridge()
            self.writerBridge = bridge
            screenCaptureManager.delegate = bridge
            try await screenCaptureManager.startCapture()

            try webcamCaptureManager.startCapture()

            if let session = webcamCaptureManager.captureSession {
                webcamPreview.show(session: session)
            }

            let tempDir = FileManager.default.temporaryDirectory
            let tempURL = tempDir.appendingPathComponent("ScreenRecording_\(UUID().uuidString).mp4")
            tempFileURL = tempURL

            let width = screenCaptureManager.captureWidth
            let height = screenCaptureManager.captureHeight

            let recordingWriter = try RecordingWriter(outputURL: tempURL, width: width, height: height)
            self.writer = recordingWriter

            // Connect bridge to writer
            bridge.onVideoSampleBuffer = { [recordingWriter] sampleBuffer in
                guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
                let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
                recordingWriter.appendVideoBuffer(pixelBuffer, presentationTime: presentationTime)
            }
            bridge.onSystemAudioSampleBuffer = { [recordingWriter] sampleBuffer in
                recordingWriter.appendSystemAudio(sampleBuffer)
            }
            bridge.onMicAudioSampleBuffer = { [recordingWriter] sampleBuffer in
                recordingWriter.appendMicAudio(sampleBuffer)
            }

            isRecording = true
            recordingDuration = 0

            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.recordingDuration += 1
                }
            }
        } catch {
            errorMessage = error.localizedDescription
            try? await screenCaptureManager.stopCapture()
            webcamCaptureManager.stopCapture()
            webcamPreview.hide()
        }
    }

    func stopRecording() async {
        guard isRecording else { return }
        isRecording = false
        timer?.invalidate()
        timer = nil

        try? await screenCaptureManager.stopCapture()
        webcamCaptureManager.stopCapture()
        webcamPreview.hide()
        writerBridge = nil

        guard let writer else { return }

        let success = await writer.finalize()

        if success, let tempURL = tempFileURL {
            presentSavePanel(tempURL: tempURL)
        } else {
            errorMessage = "Recording failed."
        }

        self.writer = nil
    }

    private func presentSavePanel(tempURL: URL) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.nameFieldStringValue = "Recording.mp4"
        panel.canCreateDirectories = true

        let response = panel.runModal()
        if response == .OK, let saveURL = panel.url {
            do {
                if FileManager.default.fileExists(atPath: saveURL.path) {
                    try FileManager.default.removeItem(at: saveURL)
                }
                try FileManager.default.moveItem(at: tempURL, to: saveURL)
            } catch {
                errorMessage = "Failed to save recording: \(error.localizedDescription)"
            }
        } else {
            try? FileManager.default.removeItem(at: tempURL)
        }
    }
}

// MARK: - Recording Writer (not actor-isolated, uses serial queue for thread safety)

private final class RecordingWriter: @unchecked Sendable {
    private let assetWriter: AVAssetWriter
    private let videoInput: AVAssetWriterInput
    private let systemAudioInput: AVAssetWriterInput
    private let micAudioInput: AVAssetWriterInput
    private let pixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor
    private let writingQueue = DispatchQueue(label: "recording.writer", qos: .userInteractive)
    private var sessionStarted = false

    init(outputURL: URL, width: Int, height: Int) throws {
        assetWriter = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let targetFPS = 60
        let averageVideoBitRate = width * height * 8

        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: averageVideoBitRate,
                AVVideoExpectedSourceFrameRateKey: targetFPS,
                AVVideoMaxKeyFrameIntervalDurationKey: 2,
            ],
        ]
        videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = true

        pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ]
        )

        let audioSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 192_000,
        ]
        systemAudioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        systemAudioInput.expectsMediaDataInRealTime = true

        micAudioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        micAudioInput.expectsMediaDataInRealTime = true

        if assetWriter.canAdd(videoInput) { assetWriter.add(videoInput) }
        if assetWriter.canAdd(systemAudioInput) { assetWriter.add(systemAudioInput) }
        if assetWriter.canAdd(micAudioInput) { assetWriter.add(micAudioInput) }

        assetWriter.startWriting()
    }

    func appendVideoBuffer(_ pixelBuffer: CVPixelBuffer, presentationTime: CMTime) {
        writingQueue.async { [self] in
            ensureSessionStarted(time: presentationTime)
            guard videoInput.isReadyForMoreMediaData else { return }
            pixelBufferAdaptor.append(pixelBuffer, withPresentationTime: presentationTime)
        }
    }

    func appendSystemAudio(_ sampleBuffer: CMSampleBuffer) {
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        writingQueue.async { [self] in
            ensureSessionStarted(time: time)
            guard systemAudioInput.isReadyForMoreMediaData else { return }
            systemAudioInput.append(sampleBuffer)
        }
    }

    func appendMicAudio(_ sampleBuffer: CMSampleBuffer) {
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        writingQueue.async { [self] in
            ensureSessionStarted(time: time)
            guard micAudioInput.isReadyForMoreMediaData else { return }
            micAudioInput.append(sampleBuffer)
        }
    }

    func finalize() async -> Bool {
        videoInput.markAsFinished()
        systemAudioInput.markAsFinished()
        micAudioInput.markAsFinished()

        return await withCheckedContinuation { continuation in
            assetWriter.finishWriting {
                continuation.resume(returning: self.assetWriter.status == .completed)
            }
        }
    }

    private func ensureSessionStarted(time: CMTime) {
        guard !sessionStarted else { return }
        assetWriter.startSession(atSourceTime: time)
        sessionStarted = true
    }
}

// MARK: - Bridge for ScreenCaptureDelegate callbacks

private final class WriterBridge: ScreenCaptureDelegate, @unchecked Sendable {
    var onVideoSampleBuffer: (@Sendable (CMSampleBuffer) -> Void)?
    var onSystemAudioSampleBuffer: (@Sendable (CMSampleBuffer) -> Void)?
    var onMicAudioSampleBuffer: (@Sendable (CMSampleBuffer) -> Void)?

    func screenCaptureManager(_ manager: ScreenCaptureManager, didOutputVideoSampleBuffer sampleBuffer: CMSampleBuffer) {
        onVideoSampleBuffer?(sampleBuffer)
    }

    func screenCaptureManager(_ manager: ScreenCaptureManager, didOutputSystemAudioSampleBuffer sampleBuffer: CMSampleBuffer) {
        onSystemAudioSampleBuffer?(sampleBuffer)
    }

    func screenCaptureManager(_ manager: ScreenCaptureManager, didOutputMicAudioSampleBuffer sampleBuffer: CMSampleBuffer) {
        onMicAudioSampleBuffer?(sampleBuffer)
    }
}
