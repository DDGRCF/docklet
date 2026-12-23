import AppKit
import ScreenCaptureKit
import WebRTC

// 所有状态和采集回调在主队列串行处理。一次只持有一个显示器的采集流。
final class Screen: NSObject, SCStreamDelegate, SCStreamOutput {
    private let source: RTCVideoSource
    private let capturer: RTCVideoCapturer
    private let displays: [SCDisplay]
    private var active: SCStream?
    private var selected = 0
    private var level = 1
    private var changing = false
    private var changed = false
    private var lastBuffer: CVPixelBuffer?
    private var lastSent: UInt64 = 0
    var firstFrame: (() -> Void)?
    var failure: (() -> Void)?

    init(source: RTCVideoSource, displays: [SCDisplay]) {
        self.source = source
        self.capturer = RTCVideoCapturer(delegate: source)
        self.displays = displays
    }

    func configure(display: Int? = nil, quality: Int? = nil) {
        if let display {
            guard displays.indices.contains(display) else { failure?(); return }
            selected = display
        }
        if let quality { level = quality }
        lastBuffer = nil
        if changing { changed = true; return }
        changing = true
        let old = active
        active = nil
        Task { @MainActor in
            do {
                if let old { try await old.stopCapture() }
                changed = false
                let display = displays[selected]
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let scale = CGFloat(filter.pointPixelScale)
                let size = Quality(width: Int(filter.contentRect.width * scale),
                                   height: Int(filter.contentRect.height * scale), level: level)
                let config = SCStreamConfiguration()
                config.width = size.width
                config.height = size.height
                config.queueDepth = 3
                config.minimumFrameInterval = CMTime(value: 1, timescale: Int32(size.fps))
                config.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
                config.showsCursor = true
                config.capturesAudio = false
                let stream = SCStream(filter: filter, configuration: config, delegate: self)
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main)
                active = stream
                try await stream.startCapture()
                changing = false
                if changed { configure() }
            } catch { failure?() }
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { if self.active === stream { self.failure?() } }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard stream === active, !changed, type == .screen, sample.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: raw) else { return }
        if status == .blank || status == .suspended { lastBuffer = nil; failure?(); return }
        guard status == .complete, let buffer = sample.imageBuffer else { return }
        lastBuffer = buffer
        send(buffer)
        firstFrame?()
        firstFrame = nil
    }

    // 静止画面补一帧，避免接收端误判超时。切屏后不重发上一屏。
    func refresh() {
        if let buffer = lastBuffer, DispatchTime.now().uptimeNanoseconds - lastSent >= 1_000_000_000 {
            send(buffer)
        }
    }

    private func send(_ buffer: CVPixelBuffer) {
        lastSent = DispatchTime.now().uptimeNanoseconds
        let frame = RTCVideoFrame(buffer: RTCCVPixelBuffer(pixelBuffer: buffer),
                                  rotation: ._0, timeStampNs: Int64(lastSent))
        source.capturer(capturer, didCapture: frame)
    }
}
