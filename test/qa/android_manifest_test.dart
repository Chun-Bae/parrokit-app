// 안드로이드 매니페스트·리소스가 지켜야 할 것(안드로이드 점검 2026-12-20).
//
// 아이폰엔 없는 안드로이드 설정이라 시뮬레이터로는 드러나지 않고, 빠지면 기능이
// 말없이 안 된다. 점검에서 찾아 고친 것이 다시 빠지지 않게 파일을 직접 읽어 본다.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/local_notification_service.dart';

void main() {
  final manifest =
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

  // 앱 위에 다른 화면(광고, 사진 고르기)이 떠 있을 때 연습 알림을 누르면 앱 화면이
  // 하나 더 생겨, 뒤로 가면 검은 화면에서 안 움직였다(안드로이드 점검 217번).
  group('앱 화면은 하나만', () {
    test('singleTop이다 — singleTask면 결제 확인하러 나갔다 올 때 구매가 취소될 수 있다', () {
      expect(manifest, contains('android:launchMode="singleTop"'));
      expect(manifest, isNot(contains('android:launchMode="singleTask"')));
    });

    test('하나 더 생기면 엔진을 건드리지 않고 닫은 뒤 원래 화면을 부른다', () {
      final activity =
          File('android/app/src/main/kotlin/com/bull/parrokit/MainActivity.kt')
              .readAsStringSync();
      expect(
          activity,
          contains(
              'if (duplicate) BLANK_ENGINE_ID else super.getCachedEngineId()'));
      expect(activity,
          contains('!duplicate && super.shouldAttachEngineToActivity()'));
      // 아이콘으로 돌아온 것이면 닫기만 한다. 원래 화면을 부르면 위에 떠 있던
      // 결제 창이 걷혀 구매가 취소된다(218번).
      expect(
          activity.indexOf('if (intent.action == Intent.ACTION_MAIN) return'),
          allOf(greaterThan(activity.indexOf('finish()')),
              lessThan(activity.indexOf('first.startActivity('))));
      expect(activity, contains('first.startActivity('));
      expect(activity, contains('Intent.FLAG_ACTIVITY_CLEAR_TOP'));
    });
  });

  /// `<uses-permission android:name="...">`이 지워지지 않은 채로 있는지.
  bool usesPermission(String name) => RegExp(
        '<uses-permission\\s+android:name="$name"\\s*/>',
      ).hasMatch(manifest);

  group('연습 알림', () {
    // flutter_local_notifications 16판부터 앱이 직접 적어야 한다. 없으면 예약 시각에
    // 알람이 울려도 받을 곳이 없어 안드로이드에서만 알림이 안 떴다.
    test('예약 알림을 띄우는 수신기와 재부팅 뒤 다시 거는 수신기가 있다', () {
      expect(
          manifest,
          contains('com.dexterous.flutterlocalnotifications.'
              'ScheduledNotificationReceiver'));
      expect(
          manifest,
          contains('com.dexterous.flutterlocalnotifications.'
              'ScheduledNotificationBootReceiver'));
      expect(manifest, contains('android.intent.action.BOOT_COMPLETED'));
      expect(
          usesPermission('android.permission.RECEIVE_BOOT_COMPLETED'), isTrue);
    });
  });

  // 규칙이 없으면 앱 폴더를 통째로 올리는데, 광고 웹뷰 캐시만 57MB라 한도(25MB)를
  // 넘어 문장·단어까지 하나도 백업되지 않았다(안드로이드 점검 190번).
  group('자동 백업', () {
    String xml(String name) =>
        File('android/app/src/main/res/xml/$name.xml').readAsStringSync();

    /// 태그 하나 안에 적힌 넣을 것들('domain:path').
    Set<String> included(String xml, String tag) {
      final body =
          RegExp('<$tag>(.*?)</$tag>', dotAll: true).firstMatch(xml)!.group(1)!;
      expect(body, isNot(contains('<exclude')));
      return {
        for (final m in RegExp('<include domain="([^"]+)" path="([^"]+)" />')
            .allMatches(body))
          '${m[1]}:${m[2]}'
      };
    }

    test('매니페스트가 두 규칙 파일을 가리킨다', () {
      expect(manifest,
          contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
      expect(manifest,
          contains('android:fullBackupContent="@xml/full_backup_content"'));
    });

    test('드라이브 백업엔 학습 자료와 클립 DB만, 영상은 안 넣는다', () {
      final cloud = included(xml('data_extraction_rules'), 'cloud-backup');
      expect(cloud, {
        'sharedpref:FlutterSharedPreferences.xml',
        'root:app_flutter/app.db',
        'root:app_flutter/app.db-journal',
        'root:app_flutter/media/thumbnails',
      });
      // DB 파일 이름을 바꾸면 백업에서 말없이 빠진다.
      expect(File('lib/data/local/app_database.dart').readAsStringSync(),
          contains("'app.db'"));
      expect(included(xml('full_backup_content'), 'full-backup-content'), cloud,
          reason: '안드로이드 11까지의 규칙도 같아야 한다');
    });

    test('새 폰으로 옮길 때는 영상까지, 로그인 기록은 안 넣는다', () {
      expect(included(xml('data_extraction_rules'), 'device-transfer'), {
        'sharedpref:FlutterSharedPreferences.xml',
        'root:app_flutter',
      });
    });
  });

  group('알림 작은 아이콘', () {
    // 바탕이 꽉 찬 런처 아이콘을 쓰면 상태 줄·알림에 덩어리로 보인다.
    const densities = ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi'];

    // 안드로이드 13+ '테마 아이콘'을 켜면 단색 층이 없는 앱만 컬러로 남았다
    // (안드로이드 점검 96번). 아이폰엔 없다.
    test('앱 아이콘에 테마 아이콘용 단색 층이 있다', () {
      final icon =
          File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml')
              .readAsStringSync();
      expect(icon, contains('<monochrome>'));
      expect(icon, contains('@drawable/ic_launcher_monochrome'));
      for (final dpi in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
        expect(
            File('android/app/src/main/res/drawable-$dpi/ic_launcher_monochrome.png')
                .existsSync(),
            isTrue,
            reason: dpi);
      }
    });

    test('흰 실루엣 아이콘이 밀도마다 있다', () {
      for (final d in densities) {
        expect(
          File('android/app/src/main/res/drawable-$d/ic_stat_parrokit.png')
              .existsSync(),
          isTrue,
          reason: d,
        );
      }
    });

    test('로컬 알림·재생 알림·커뮤니티 푸시가 모두 그 아이콘을 쓴다', () {
      // lib 전체에서 알림 아이콘을 정하는 곳을 찾는다. 파일 이름으로 적어 두면
      // 새로 생긴 곳을 놓친다(`guard_scope_test.dart`).
      final setters = RegExp(
          r"AndroidInitializationSettings\('([^']+)'\)|androidNotificationIcon:\s*'([^']+)'");
      final found = <String>[];
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        for (final m in setters.allMatches(f.readAsStringSync())) {
          final icon = m.group(1) ?? m.group(2)!;
          found.add(icon);
          expect(icon, contains('ic_stat_parrokit'), reason: f.path);
        }
      }
      // 로컬 알림과 재생 알림, 둘 다 찾아야 한다.
      expect(found.length, greaterThanOrEqualTo(2), reason: '$found');
      expect(
        RegExp(r'default_notification_icon"\s*android:resource="@drawable/ic_stat_parrokit"')
            .hasMatch(manifest),
        isTrue,
      );
    });
  });

  group('권한', () {
    // 쓰는 곳이 없는데 Play 목록에 '카메라'·'음악 및 오디오'가 떠 있었다.
    test('카메라·오디오 파일 읽기 권한을 두지 않는다', () {
      expect(usesPermission('android.permission.CAMERA'), isFalse);
      expect(usesPermission('android.permission.READ_MEDIA_AUDIO'), isFalse);
    });
  });

  group('재생 알림 단추', () {
    // audio_service는 알림 단추를 MediaButtonReceiver로 보낸다. 받을 곳이 없어
    // 안드로이드 7~12에서 알림 단추가 아무것도 안 했다(안드로이드 점검 165).
    // 수신기만 있고 서비스에 미디어 브라우저 필터가 없으면 수신기가 앱을 죽인다.
    String block(String tag, String name) =>
        RegExp('<$tag\\s+android:name="$name"[\\s\\S]*?</$tag>')
            .firstMatch(manifest)
            ?.group(0) ??
        '';

    test('알림 단추를 받는 수신기와 그것이 찾는 서비스 필터가 같이 있다', () {
      final receiver =
          block('receiver', 'com.ryanheise.audioservice.MediaButtonReceiver');
      expect(receiver, contains('android.intent.action.MEDIA_BUTTON'));
      final service =
          block('service', 'com.ryanheise.audioservice.AudioService');
      expect(service, contains('android.media.browse.MediaBrowserService'));
    });

    test('재생 서비스와 수신기를 다른 앱에 열지 않는다', () {
      for (final (tag, name) in [
        ('receiver', 'com.ryanheise.audioservice.MediaButtonReceiver'),
        ('service', 'com.ryanheise.audioservice.AudioService'),
      ]) {
        expect(block(tag, name), contains('android:exported="false"'),
            reason: name);
      }
    });
  });

  group('다른 앱 찾기(queries)', () {
    // 안드로이드 11+는 TTS 엔진이 보이도록 적어야 한다(flutter_tts README).
    test('TTS 엔진과 음성 인식을 찾을 수 있다', () {
      expect(manifest, contains('android.intent.action.TTS_SERVICE'));
      expect(manifest, contains('android.speech.RecognitionService'));
    });
  });

  group('앱 이름', () {
    test('홈 화면 이름이 아이폰과 같다', () {
      expect(manifest, contains('android:label="@string/app_name"'));
      final strings = File('android/app/src/main/res/values/strings.xml')
          .readAsStringSync();
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      final android = RegExp(r'<string name="app_name">([^<]+)</string>')
          .firstMatch(strings)!
          .group(1);
      final ios =
          RegExp(r'<key>CFBundleDisplayName</key>\s*<string>([^<]+)</string>')
              .firstMatch(plist)!
              .group(1);
      expect(android, ios);
    });

    // 예전 결제(iamport)가 쓰던 parrokit:// 스킴이 남아, 아무 링크나 앱을 열어
    // 'Page Not Found / GoException' 영어 화면을 띄웠다(안드로이드 점검 57번).
    // 아이폰엔 이 스킴이 없다. 쓰는 곳이 생기면 라우터가 받는 길과 함께 넣는다.
    test('쓰지 않는 parrokit:// 딥링크를 열지 않는다', () {
      expect(manifest, isNot(contains('android:scheme="parrokit"')));
    });

    // 앱 뒤에서 온 것(FCM이 띄움)과 앞에서 온 것(앱이 띄움)이 한 채널에 들어가야
    // 휴대폰 설정에서 한 번에 켜고 끈다(안드로이드 점검 188번).
    test('커뮤니티 푸시의 채널이 앱이 만드는 채널과 같다', () {
      final id =
          RegExp(r'default_notification_channel_id"\s+android:value="([^"]+)"')
              .firstMatch(manifest)
              ?.group(1);
      expect(id, communityPushChannel.id);
      expect(communityPushChannel.name, matches(RegExp(r'[가-힣]')));
    });

    // 갱신만 하고 아직 앱을 안 연 휴대폰에는 위 채널이 없어 FCM이 제 기본 채널로
    // 띄운다. 기본 채널 이름을 정하지 않으면 FCM이 'Miscellaneous'(영어, 번역 없음)로 만들어 설정 > 앱 >
    // 알림에 그대로 보였다(안드로이드 점검 87번). 아이폰엔 채널이 없다.
    test('커뮤니티 푸시 알림 채널 이름이 한국어다', () {
      final strings = File('android/app/src/main/res/values/strings.xml')
          .readAsStringSync();
      final label = RegExp(
              r'<string name="fcm_fallback_notification_channel_label">([^<]+)</string>')
          .firstMatch(strings)
          ?.group(1);
      expect(label, isNotNull);
      expect(label, matches(RegExp(r'[가-힣]')));
    });
  });
}
