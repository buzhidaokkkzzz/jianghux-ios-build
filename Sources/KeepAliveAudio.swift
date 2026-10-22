import AVFoundation

/// 后台保活：iOS 没有前台服务，采用"静音音频循环"让系统不挂起 App，
/// 从而让各号位 WebView 里的 JS 定时器在后台继续运行（尽力而为）。
final class KeepAliveAudio {
    static let shared = KeepAliveAudio()
    private var player: AVAudioPlayer?
    private(set) var isActive = false

    func setEnabled(_ on: Bool) {
        if on && !isActive {
            start()
        } else if !on && isActive {
            stop()
        }
    }

    private func start() {
        do {
            let session = AVAudioSession.sharedInstance()
            // mixWithOthers：不打断用户正在听的音乐
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let url = try Self.writeSilentWav()
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = -1
            p.volume = 0.01
            p.play()
            player = p
            isActive = true
        } catch {
            NSLog("KeepAliveAudio start failed: \(error)")
        }
    }

    private func stop() {
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        isActive = false
    }

    /// 运行时生成 1 秒静音 WAV（8000Hz 16bit 单声道）
    private static func writeSilentWav() throws -> URL {
        let sampleRate = 8_000
        let dataSize = sampleRate * 2
        let data = NSMutableData()

        func str(_ s: String) { data.append(s.data(using: .ascii)!) }
        func le16(_ v: UInt16) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 2)) }
        func le32(_ v: UInt32) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 4)) }

        str("RIFF"); le32(UInt32(36 + dataSize)); str("WAVE")
        str("fmt "); le32(16); le16(1); le16(1)
        le32(UInt32(sampleRate)); le32(UInt32(sampleRate * 2)); le16(2); le16(16)
        str("data"); le32(UInt32(dataSize))
        data.append(Data(count: dataSize))

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("jianghu_silence.wav")
        try data.write(to: url)
        return url
    }
}
