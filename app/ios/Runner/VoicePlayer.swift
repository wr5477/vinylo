import AVFoundation
import Flutter

/// Plays a word the natural voice made (a WAV file in memory) while other music gets quieter.
///
/// Channel `vinylo/voice`: `play` (bytes) answers when the sound has ended or was stopped; `stop`.
final class VoicePlayer: NSObject, AVAudioPlayerDelegate {
  private static var instance: VoicePlayer?

  static func attach(messenger: FlutterBinaryMessenger) {
    let voice = VoicePlayer()
    instance = voice
    FlutterMethodChannel(name: "vinylo/voice", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in voice.handle(call, result) }
  }

  static func stop() { instance?.end(nil) }

  private var player: AVAudioPlayer?
  private var playing: FlutterResult?

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "play":
      guard let wav = call.arguments as? FlutterStandardTypedData else {
        result(FlutterError(code: "failed", message: "Missing sound", details: nil))
        return
      }
      end(nil)
      do {
        let session = AVAudioSession.sharedInstance()
        // Music that Vinylo keeps paused has to stay paused: the session is not opened to it.
        try session.setCategory(.playback, mode: .default, options: OtherAudioBridge.isHolding ? [] : [.mixWithOthers, .duckOthers])
        try session.setActive(true)
        let p = try AVAudioPlayer(data: wav.data)
        p.delegate = self
        player = p
        playing = result
        if !p.play() { end(FlutterError(code: "failed", message: "Could not play", details: nil)) }
      } catch {
        result(FlutterError(code: "failed", message: "\(error)", details: nil))
      }
    case "stop":
      end(nil)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
    if p === player { end(nil) }
  }

  /// Other music gets its loudness back; music that Vinylo paused is not started again.
  private func end(_ answer: Any?) {
    guard let p = player else { return }
    let r = playing
    player = nil
    playing = nil
    p.stop()
    if !OtherAudioBridge.isHolding {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    r?(answer)
  }
}
