import AVFoundation
import Flutter
import NaturalLanguage
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  /// 플러그인들(FCM·flutter_local_notifications)이 잡아 둔 알림 델리게이트.
  /// 우리가 가로챈 뒤에도 하던 일을 그대로 하도록 넘겨준다.
  private weak var pluginNotificationDelegate: UNUserNotificationCenterDelegate?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 플러그인들이 오디오 세션을 만지기 전에 건다. 블루투스 이어폰이 통화용
    // (물먹은 소리)으로 넘어가지 않게 한다.
    AudioSessionGuard.install()

    GeneratedPluginRegistrant.register(with: self)

    // 영상과 소리를 한 플레이어로 다루는 네이티브 플레이어(5차).
    if let registrar = registrar(forPlugin: "NativePlayer") {
      NativePlayerPlugin.register(with: registrar)
    }

    // 손을 안 대고 듣는 동안 화면을 켜 둔다
    // (lib/core/shared/utils/keep_screen_on.dart).
    if let registrar = registrar(forPlugin: "ScreenOn") {
      FlutterMethodChannel(
        name: "parrokit/screen_on", binaryMessenger: registrar.messenger()
      ).setMethodCallHandler { call, result in
        guard call.method == "set", let on = call.arguments as? Bool else {
          result(FlutterMethodNotImplemented)
          return
        }
        UIApplication.shared.isIdleTimerDisabled = on
        result(nil)
      }
    }

    // 띄어쓰기 없는 일본어·중국어를 낱말로 나눈다(lib/core/content/word_split.dart).
    if let registrar = registrar(forPlugin: "WordSplit") {
      FlutterMethodChannel(
        name: "parrokit/word_split", binaryMessenger: registrar.messenger()
      ).setMethodCallHandler { call, result in
        guard call.method == "split", let args = call.arguments as? [String: Any],
          let text = args["text"] as? String
        else {
          result(FlutterMethodNotImplemented)
          return
        }
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.setLanguage(
          args["language"] as? String == "ja" ? .japanese : .simplifiedChinese)
        tokenizer.string = text
        result(tokenizer.tokens(for: text.startIndex..<text.endIndex).map { String(text[$0]) })
      }
    }

    // 옛 한국어 글자표(CP949)로 적힌 자막 파일을 읽는다
    // (lib/features/content-studio/captioning/data/services/subtitle_file_reader.dart).
    if let registrar = registrar(forPlugin: "KoreanText") {
      FlutterMethodChannel(
        name: "parrokit/korean_text", binaryMessenger: registrar.messenger()
      ).setMethodCallHandler { call, result in
        guard call.method == "decode",
          let bytes = call.arguments as? FlutterStandardTypedData
        else {
          result(FlutterMethodNotImplemented)
          return
        }
        let cp949 = CFStringConvertEncodingToNSStringEncoding(
          CFStringEncoding(CFStringEncodings.dosKorean.rawValue))
        result(String(data: bytes.data, encoding: String.Encoding(rawValue: cp949)))
      }
    }

    // 내 목소리를 담는다(lib/core/speech/my_voice.dart).
    if let registrar = registrar(forPlugin: "MyVoice") {
      MyVoice.shared.attach(registrar.messenger())
    }

    // 앱을 보고 있는 동안에도 연습 알림이 배너로 뜨게 한다.
    // iOS는 앱이 앞에 있으면 알림을 앱에 넘기고 띄울지 말지를 앱이 정하는데,
    // 플러그인이 잡은 델리게이트가 아무것도 띄우지 않아 알림이 조용히
    // 지나갔다(5차, 사용자 확인).
    let center = UNUserNotificationCenter.current()
    pluginNotificationDelegate = center.delegate
    center.delegate = self

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// 연습 알림이 쓰는 id 범위(LocalNotificationService.practiceIdBase와 같다).
  private func isPracticeReminder(_ notification: UNNotification) -> Bool {
    guard let id = Int(notification.request.identifier) else { return false }
    return id >= 9100 && id < 9160
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler:
      @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    if isPracticeReminder(notification) {
      if #available(iOS 14.0, *) {
        completionHandler([.banner, .list, .sound])
      } else {
        completionHandler([.alert, .sound])
      }
      return
    }
    // 나머지(커뮤니티 푸시 등)는 하던 대로.
    if let delegate = pluginNotificationDelegate,
       delegate.responds(
         to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:willPresent:withCompletionHandler:))) {
      delegate.userNotificationCenter?(
        center, willPresent: notification, withCompletionHandler: completionHandler)
      return
    }
    super.userNotificationCenter(
      center, willPresent: notification, withCompletionHandler: completionHandler)
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    // 알림을 눌렀을 때의 처리는 플러그인이 그대로 받아야 한다.
    if let delegate = pluginNotificationDelegate,
       delegate.responds(
         to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:didReceive:withCompletionHandler:))) {
      delegate.userNotificationCenter?(
        center, didReceive: response, withCompletionHandler: completionHandler)
      return
    }
    super.userNotificationCenter(
      center, didReceive: response, withCompletionHandler: completionHandler)
  }
}

/// 앱 화면 전체를 담는 뷰 컨트롤러(Main.storyboard가 쓴다).
///
/// 아이패드(iPadOS 26부터)에서 창을 줄이면 왼쪽 위에 창 단추(점 세 개)가 앱 위에
/// 뜬다. 우리 뒤로·닫기 단추가 바로 그 자리라, 누르면 창 단추가 커지고 한 번 더
/// 누르면 앱이 닫혔다. 창 단추 높이만큼 위 여백을 늘려 모든 화면을 그 아래에서
/// 시작하게 한다. 전체 화면과 아이폰에서는 0이라 달라지지 않는다.
final class ParrokitViewController: FlutterViewController {
  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    stayBelowWindowControls()
  }

  override func viewSafeAreaInsetsDidChange() {
    super.viewSafeAreaInsetsDidChange()
    stayBelowWindowControls()
  }

  private func stayBelowWindowControls() {
    guard #available(iOS 26.0, *), traitCollection.userInterfaceIdiom == .pad,
      let window = viewIfLoaded?.window, let screen = window.windowScene?.screen
    else { return }
    // 전체 화면에는 창 단추가 없다. 그때도 이 값은 화면의 둥근 모서리만큼 0보다 커서,
    // 창이 화면보다 작을 때만 쓴다.
    let windowed =
      window.bounds.width < screen.bounds.width - 1
      || window.bounds.height < screen.bounds.height - 1
    // 뷰가 아니라 창에서 잰다. 뷰의 값에는 아래에서 우리가 더한 여백이 섞인다.
    let withControls = window.edgeInsets(for: .safeArea(cornerAdaptation: .vertical)).top
    let extra = windowed ? max(0, withControls - window.safeAreaInsets.top) : 0
    if abs(additionalSafeAreaInsets.top - extra) > 0.5 {
      additionalSafeAreaInsets.top = extra
    }
  }
}

/// 내 목소리를 이 폰의 파일 하나에 담는다. 오디오 세션은 다트 쪽
/// AppAudioSession이 맞춰 둔 것을 그대로 쓴다.
final class MyVoice {
  static let shared = MyVoice()
  private var recorder: AVAudioRecorder?

  func attach(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "parrokit/my_voice", binaryMessenger: messenger)
      .setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "start":
          guard let self, let path = call.arguments as? String else {
            result("failed")
            return
          }
          AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
              result(granted ? self.record(path) : "denied")
            }
          }
        case "stop":
          result(self?.stop() ?? false)
        case "level":
          self?.recorder?.updateMeters()
          result(Double(self?.recorder?.peakPower(forChannel: 0) ?? -160))
        default:
          result(FlutterMethodNotImplemented)
        }
      }
  }

  private func record(_ path: String) -> String {
    _ = stop()
    do {
      try AVAudioSession.sharedInstance().setActive(true)
      let next = try AVAudioRecorder(
        url: URL(fileURLWithPath: path),
        settings: [
          AVFormatIDKey: kAudioFormatMPEG4AAC,
          AVSampleRateKey: 44100,
          AVNumberOfChannelsKey: 1,
          AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ])
      next.isMeteringEnabled = true
      guard next.record() else { return "failed" }
      recorder = next
      return "ok"
    } catch {
      return "failed"
    }
  }

  /// 담긴 것이 있으면 true. 켜자마자 끈 것은 버린다.
  private func stop() -> Bool {
    guard let now = recorder else { return false }
    recorder = nil
    let kept = now.currentTime > 0.3
    now.stop()
    return kept
  }
}
