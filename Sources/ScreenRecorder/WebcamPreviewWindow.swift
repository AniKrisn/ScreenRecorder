import AppKit
import AVFoundation

/// A floating, borderless, always-on-top circular window that shows the live webcam feed.
final class WebcamPreviewWindow: @unchecked Sendable {
    private var panel: NSPanel?
    private var previewLayer: AVCaptureVideoPreviewLayer?

    private let diameter: CGFloat = 200
    private let padding: CGFloat = 30

    @MainActor
    func show(session: AVCaptureSession) {
        guard panel == nil else { return }

        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame

        let origin = CGPoint(
            x: screenFrame.origin.x + padding,
            y: screenFrame.origin.y + padding
        )
        let frame = NSRect(origin: origin, size: CGSize(width: diameter, height: diameter))

        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        panel.isMovable = false

        let containerView = NSView(frame: NSRect(origin: .zero, size: CGSize(width: diameter, height: diameter)))
        containerView.wantsLayer = true
        containerView.layer?.cornerRadius = diameter / 2
        containerView.layer?.masksToBounds = true
        containerView.layer?.borderWidth = 3
        containerView.layer?.borderColor = NSColor.white.withAlphaComponent(0.8).cgColor

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = containerView.bounds
        layer.cornerRadius = diameter / 2
        layer.masksToBounds = true
        containerView.layer?.addSublayer(layer)

        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }

        panel.contentView = containerView
        panel.orderFrontRegardless()

        self.panel = panel
        self.previewLayer = layer
    }

    @MainActor
    func hide() {
        panel?.orderOut(nil)
        panel = nil
        previewLayer = nil
    }
}
