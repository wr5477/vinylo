import AVFoundation
import Flutter

/// Pauses and resumes another music app (Spotify, YouTube Music, Melon, …) on iOS, where Vinylo
/// cannot send it play/pause like earphones do (QA #47). It works the way a phone call does:
///
/// - `pauseOthers`: Vinylo takes the audio session without mixing and plays a moment of silence,
///   so iOS interrupts the app that was playing and it pauses itself.
/// - `resumeOthers`: Vinylo gives the session back with `notifyOthersOnDeactivation`, the "call
///   ended" signal. Apps that honour it start again; the Dart side checks with `isOtherAudioPlaying`
///   and opens the music app when nothing plays.
/// - `isOtherAudioPlaying`: some other app is making sound right now (which one is not known).
///
/// The silence plays only when the user taps pause; nothing keeps running in the background.
final class OtherAudioBridge {
  private static var instance: OtherAudioBridge?

  /// Whether the other app is kept paused by Vinylo. Letting the audio session go then is the "call
  /// ended" signal and starts the music again, so Vinylo's own voices must not (Jun, 12/30). When the
  /// user has started the music in that app meanwhile, it is not paused by Vinylo any more.
  static var isHolding: Bool { instance?.keepsPaused ?? false }

  static func attach(messenger: FlutterBinaryMessenger) {
    let bridge = OtherAudioBridge()
    instance = bridge
    FlutterMethodChannel(name: "vinylo/other_audio", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in bridge.handle(call, result) }
  }

  /// iOS answers `setActive` only when the other app has faded out (about 0.8 s for Spotify). On the
  /// main thread that froze the screen, so the session is used here, one call after another.
  private let queue = DispatchQueue(label: "vinylo.other_audio", qos: .userInitiated)
  private var player: AVAudioPlayer?

  private enum Hold { case none, pausing, paused }
  private let lock = NSLock()
  private var _hold = Hold.none
  private var hold: Hold {
    get { lock.lock(); defer { lock.unlock() }; return _hold }
    set { lock.lock(); _hold = newValue; lock.unlock() }
  }

  private var keepsPaused: Bool {
    switch hold {
    case .none: return false
    case .pausing: return true // still fading out
    case .paused:
      if session.isOtherAudioPlaying {
        hold = .none
        return false
      }
      return true
    }
  }

  private var session: AVAudioSession { AVAudioSession.sharedInstance() }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "pauseOthers":
      hold = .pausing
      queue.async {
        do {
          try self.pauseOthers()
          DispatchQueue.main.async { result(nil) }
        } catch {
          self.hold = .none
          DispatchQueue.main.async {
            result(FlutterError(code: "audio_session", message: "\(error)", details: nil))
          }
        }
      }
    case "resumeOthers":
      // A word still sounding would keep the session from being let go.
      VoicePlayer.stop()
      queue.async {
        self.resumeOthers()
        DispatchQueue.main.async { result(nil) }
      }
    case "isHolding":
      result(keepsPaused)
    case "isOtherAudioPlaying":
      result(session.isOtherAudioPlaying)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func pauseOthers() throws {
    // .playback without .mixWithOthers: activating it interrupts whatever else is playing.
    try session.setCategory(.playback, mode: .default, options: [])
    try session.setActive(true)
    hold = .paused
    if player == nil { player = try AVAudioPlayer(data: Self.silence()) }
    player?.currentTime = 0
    player?.play()
  }

  private func resumeOthers() {
    player?.stop()
    guard hold != .none else { return }
    hold = .none
    // The interrupted app gets "interruption ended, should resume".
    try? session.setActive(false, options: .notifyOthersOnDeactivation)
    // Back to iOS's default category so Vinylo's other sounds behave as before.
    try? session.setCategory(.soloAmbient)
  }

  /// Half a second of silence as a 16-bit mono WAV file.
  private static func silence(seconds: Double = 0.5, rate: Int = 44_100) -> Data {
    let samples = Int(Double(rate) * seconds)
    let dataBytes = samples * 2
    var d = Data()
    func u32(_ v: Int) { var x = UInt32(v).littleEndian; d.append(Data(bytes: &x, count: 4)) }
    func u16(_ v: Int) { var x = UInt16(v).littleEndian; d.append(Data(bytes: &x, count: 2)) }
    d.append("RIFF".data(using: .ascii)!)
    u32(36 + dataBytes)
    d.append("WAVE".data(using: .ascii)!)
    d.append("fmt ".data(using: .ascii)!)
    u32(16)
    u16(1) // PCM
    u16(1) // mono
    u32(rate)
    u32(rate * 2) // bytes per second
    u16(2) // block align
    u16(16) // bits per sample
    d.append("data".data(using: .ascii)!)
    u32(dataBytes)
    d.append(Data(count: dataBytes))
    return d
  }
}
