import AppKit
import VideoToolbox
import WebRTC

final class Peer: NSObject, RTCPeerConnectionDelegate, RTCDataChannelDelegate {
    let source: RTCVideoSource
    let input = Input()
    private let factory: RTCPeerConnectionFactory
    private let rights: Int
    private var connection: RTCPeerConnection?
    private var channel: RTCDataChannel?
    private var offered = false
    private var answered = false
    private var remoteICE: [String] = []
    private var localICE: [String] = []
    private var sent = 0
    private let backlog = DispatchSemaphore(value: 64)
    var connected: (() -> Void)?
    var live = false

    // 探测结束立即释放会话。实际编码由 WebRTC 负责，避免重复压缩。
    private static func canEncodeAVC() -> Bool {
        var session: VTCompressionSession?
        let options = [
            kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder as String: true,
            kVTVideoEncoderSpecification_EnableLowLatencyRateControl as String: true
        ] as CFDictionary
        let result = VTCompressionSessionCreate(
            allocator: nil, width: 1280, height: 720, codecType: kCMVideoCodecType_H264,
            encoderSpecification: options, imageBufferAttributes: nil,
            compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
            compressionSessionOut: &session)
        guard result == noErr, let session else { return false }
        defer { VTCompressionSessionInvalidate(session) }
        return VTCompressionSessionPrepareToEncodeFrames(session) == noErr
    }

    init(h264: Bool, rights: Int) {
        RTCInitializeSSL()
        let encoder = RTCDefaultVideoEncoderFactory()
        let preferAVC = h264 && Self.canEncodeAVC()
        let codecs = encoder.supportedCodecs()
        let avc = codecs.first { codec in
            codec.name.uppercased() == "H264" && codec.parameters["packetization-mode"] == "1" &&
            codec.parameters["profile-level-id"]?.lowercased().hasPrefix("42") == true
        }
        if let preferred = (preferAVC ? avc : nil) ?? codecs.first(where: { $0.name.uppercased() == "VP8" }) {
            encoder.preferredCodec = preferred
        }
        let factory = RTCPeerConnectionFactory(encoderFactory: encoder, decoderFactory: RTCDefaultVideoDecoderFactory())
        self.factory = factory
        source = factory.videoSource(forScreenCast: true)
        self.rights = rights
        super.init()
    }

    func start(controlRequested: Bool) {
        let config = RTCConfiguration()
        config.sdpSemantics = .unifiedPlan
        config.bundlePolicy = .maxBundle
        config.iceServers = []
        let constraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: nil)
        guard let pc = factory.peerConnection(with: config, constraints: constraints, delegate: self)
        else { finish("failed") }
        connection = pc
        let track = factory.videoTrack(with: source, trackId: "screen")
        let options = RTCRtpTransceiverInit()
        options.direction = .sendOnly
        guard pc.addTransceiver(with: track, init: options) != nil else { finish("failed") }
        if controlRequested {
            guard let data = pc.dataChannel(forLabel: "input-\(rights)", configuration: RTCDataChannelConfiguration())
            else { finish("failed") }
            channel = data
            data.delegate = self
        }
        pc.offer(for: constraints) { offer, error in
            guard error == nil, let offer, offer.sdp.utf8.count <= 32768,
                  let bytes = try? JSONEncoder().encode(offer.sdp) else { finish("failed") }
            pc.setLocalDescription(offer) { error in
                DispatchQueue.main.async {
                    guard error == nil else { finish("failed") }
                    output(String(decoding: bytes, as: UTF8.self))
                    self.offered = true
                    self.localICE.forEach { output("ice " + $0) }
                    self.localICE.removeAll()
                }
            }
        }
    }

    func answer(_ text: String) {
        guard offered, let connection else { finish("failed") }
        connection.setRemoteDescription(RTCSessionDescription(type:.answer, sdp:text)) { error in
            DispatchQueue.main.async {
                guard error == nil else { finish("failed") }
                self.answered = true
                self.remoteICE.forEach(self.add)
                self.remoteICE.removeAll()
            }
        }
    }

    func add(_ candidate: String) {
        guard answered else { remoteICE.append(candidate); return }
        connection?.add(RTCIceCandidate(sdp: candidate, sdpMLineIndex: 0, sdpMid: nil)) { error in
            if error != nil { finish("failed") }
        }
    }

    func peerConnection(_ pc: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
        guard candidate.sdpMLineIndex == 0, Commands.validICE(candidate.sdp) else { return }
        DispatchQueue.main.async {
            guard self.sent < 32 else { return }
            self.sent += 1
            if self.offered { output("ice " + candidate.sdp) }
            else { self.localICE.append(candidate.sdp) }
        }
    }

    func peerConnection(_ pc: RTCPeerConnection, didChange state: RTCPeerConnectionState) {
        DispatchQueue.main.async {
            switch state {
            case .connected:
                self.connected?()
                self.connected = nil
            case .failed, .closed, .disconnected: finish("interrupted")
            default: break
            }
        }
    }

    func dataChannel(_ dataChannel: RTCDataChannel, didReceiveMessageWith buffer: RTCDataBuffer) {
        guard rights & 3 == 3, !buffer.isBinary, buffer.data.count <= 4098,
              let raw = String(data: buffer.data, encoding: .utf8), let event = Control(raw) else { return }
        guard backlog.wait(timeout: .now()) == .success else { finish("interrupted") }
        let deadline = DispatchTime.now() + .milliseconds(250)
        DispatchQueue.main.async {
            defer { self.backlog.signal() }
            guard self.live, self.channel === dataChannel, dataChannel.readyState == .open else { return }
            guard DispatchTime.now() <= deadline, sessionAvailable() else { finish("interrupted") }
            self.input.apply(event, paste: self.rights & 4 != 0)
        }
    }

    func dataChannelDidChangeState(_ channel: RTCDataChannel) {
        if channel.readyState == .closed { finish("interrupted") }
    }
    func peerConnection(_ pc: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) { dataChannel.close() }
    func peerConnection(_ pc: RTCPeerConnection, didChange state: RTCSignalingState) {}
    func peerConnection(_ pc: RTCPeerConnection, didChange state: RTCIceConnectionState) {}
    func peerConnection(_ pc: RTCPeerConnection, didChange state: RTCIceGatheringState) {}
    func peerConnection(_ pc: RTCPeerConnection, didAdd stream: RTCMediaStream) {}
    func peerConnection(_ pc: RTCPeerConnection, didRemove stream: RTCMediaStream) {}
    func peerConnection(_ pc: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {}
    func peerConnectionShouldNegotiate(_ pc: RTCPeerConnection) {}
}
