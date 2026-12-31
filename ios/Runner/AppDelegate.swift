import Flutter
import UIKit
import AVFoundation
import ARKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var pronunciationPlayer: AVAudioPlayer?
  private let speech = AVSpeechSynthesizer()
  private var audioChannel: FlutterMethodChannel?
  private var arChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func stopAudio() {
    pronunciationPlayer?.stop()
    pronunciationPlayer = nil
    speech.stopSpeaking(at: .immediate)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ShuleXpertDictionaryAudio") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "shule_xpert/dictionary_audio",
      binaryMessenger: registrar.messenger()
    )
    audioChannel = channel
    let ar = FlutterMethodChannel(
      name: "shule_xpert/ar",
      binaryMessenger: registrar.messenger()
    )
    arChannel = ar
    ar.setMethodCallHandler { [weak self] call, result in
      guard call.method == "open" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard ARWorldTrackingConfiguration.isSupported else {
        result(FlutterError(
          code: "unsupported",
          message: "This device does not support augmented reality. You can still rotate and zoom the 3D model here.",
          details: nil
        ))
        return
      }
      guard let args = call.arguments as? [String: Any],
            let model = args["model"] as? String,
            model.range(
              of: "^assets/models/[a-z_]+\\.glb$",
              options: .regularExpression
            ) != nil else {
        result(FlutterError(code: "invalid_model", message: "Unable to open this 3D model.", details: nil))
        return
      }
      let key = FlutterDartProject.lookupKey(forAsset: model)
      var generatedPath: String? = nil
      if let generated = args["data"] as? FlutterStandardTypedData {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("explorer_generated.glb")
        do {
          try generated.data.write(to: url, options: .atomic)
          generatedPath = url.path
        } catch {
          result(FlutterError(code: "invalid_model", message: error.localizedDescription, details: nil))
          return
        }
      }
      guard let path = generatedPath ?? Bundle.main.path(forResource: key, ofType: nil) else {
        result(FlutterError(code: "missing_model", message: "Unable to find this 3D model.", details: nil))
        return
      }
      do {
        let hidden = Set(args["hidden"] as? [String] ?? [])
        let node = try ExplorerGLB.load(url: URL(fileURLWithPath: path), hidden: hidden)
        let controller = ExplorerARViewController(
          modelNode: node,
          title: args["title"] as? String ?? ""
        )
        let root = UIApplication.shared.connectedScenes
          .compactMap { $0 as? UIWindowScene }
          .flatMap { $0.windows }
          .first(where: { $0.isKeyWindow })?.rootViewController
          ?? self?.window?.rootViewController
        guard var presenter = root else {
          result(FlutterError(code: "unavailable", message: "Unable to open augmented reality.", details: nil))
          return
        }
        while let presented = presenter.presentedViewController {
          presenter = presented
        }
        presenter.present(controller, animated: true)
        result(nil)
      } catch {
        result(FlutterError(code: "invalid_model", message: error.localizedDescription, details: nil))
      }
    }
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "unavailable", message: nil, details: nil))
        return
      }
      switch call.method {
      case "play":
        self.stopAudio()
        guard let args = call.arguments as? [String: Any],
              let data = args["bytes"] as? FlutterStandardTypedData else {
          result(FlutterError(code: "invalid_audio", message: nil, details: nil))
          return
        }
        do {
          try AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
          try AVAudioSession.sharedInstance().setActive(true)
          let player = try AVAudioPlayer(data: data.data)
          self.pronunciationPlayer = player
          if player.play() {
            result(nil)
          } else {
            result(FlutterError(code: "playback_failed", message: nil, details: nil))
          }
        } catch {
          result(FlutterError(code: "playback_failed", message: error.localizedDescription, details: nil))
        }
      case "speak":
        self.stopAudio()
        let args = call.arguments as? [String: Any]
        let text = args?["text"] as? String ?? ""
        let language = args?["language"] as? String ?? "en-US"
        guard let voice = AVSpeechSynthesisVoice(language: language) else {
          result(FlutterError(code: "tts_unavailable", message: nil, details: nil))
          return
        }
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        self.speech.speak(utterance)
        result(nil)
      case "stop":
        self.stopAudio()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
