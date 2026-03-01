import AVFoundation
import CoreImage

final class WebcamCaptureManager: NSObject, @unchecked Sendable {
    private(set) var captureSession: AVCaptureSession?
    private let frameLock = NSLock()
    private var _latestFrame: CIImage?

    /// Thread-safe access to the most recent webcam frame
    var latestFrame: CIImage? {
        frameLock.lock()
        defer { frameLock.unlock() }
        return _latestFrame
    }

    func startCapture() throws {
        let session = AVCaptureSession()
        if session.canSetSessionPreset(.hd1920x1080) {
            session.sessionPreset = .hd1920x1080
        } else if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        } else if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        } else {
            session.sessionPreset = .medium
        }

        guard let camera = AVCaptureDevice.default(for: .video) else {
            throw WebcamCaptureError.noCamera
        }

        let input = try AVCaptureDeviceInput(device: camera)
        guard session.canAddInput(input) else {
            throw WebcamCaptureError.cannotAddInput
        }
        session.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: DispatchQueue(label: "webcam.capture"))

        guard session.canAddOutput(output) else {
            throw WebcamCaptureError.cannotAddOutput
        }
        session.addOutput(output)

        session.startRunning()
        self.captureSession = session
    }

    func stopCapture() {
        captureSession?.stopRunning()
        captureSession = nil
        frameLock.lock()
        _latestFrame = nil
        frameLock.unlock()
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension WebcamCaptureManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        frameLock.lock()
        _latestFrame = ciImage
        frameLock.unlock()
    }
}

// MARK: - Errors

enum WebcamCaptureError: Error, LocalizedError {
    case noCamera
    case cannotAddInput
    case cannotAddOutput

    var errorDescription: String? {
        switch self {
        case .noCamera:
            return "No webcam found."
        case .cannotAddInput:
            return "Cannot add camera input to capture session."
        case .cannotAddOutput:
            return "Cannot add video output to capture session."
        }
    }
}
