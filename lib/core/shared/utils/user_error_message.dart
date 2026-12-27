import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';

/// 예외를 사용자에게 보일 한 줄로 바꾼다.
///
/// 예전에는 '저장 실패: $e'처럼 예외 원문(영어, 파일 경로, 클래스 이름)을 그대로
/// 토스트에 띄웠다(5차). 앱이 직접 한국어로 적은 이유는 살리고, 나머지는
/// [fallback]으로 대신한다. 원문은 부르는 쪽에서 로그로 남긴다.
String userErrorMessage(Object error, {required String fallback}) {
  if (isDiskFullError(error)) return diskFullMessage;
  if (error is SocketException || error is TimeoutException) {
    return _network;
  }
  // Firebase 오류는 영어 문장이라 코드로 고른다(FirebaseAuthException 포함).
  if (error is FirebaseException) {
    return switch (error.code) {
      'network-request-failed' || 'unavailable' => _network,
      'too-many-requests' => '요청이 너무 많아요. 잠시 뒤 다시 시도해 주세요.',
      'requires-recent-login' => '보안을 위해 로그아웃 후 다시 로그인한 뒤 시도해 주세요.',
      'user-disabled' => '이용이 정지된 계정이에요. 문의해 주세요.',
      'account-exists-with-different-credential' =>
        '이 이메일은 다른 방법으로 가입돼 있어요. 처음 가입한 방법으로 로그인해 주세요.',
      _ => fallback,
    };
  }
  final raw = switch (error) {
    StateError(:final message) => message,
    ArgumentError(:final message) => '${message ?? ''}',
    _ => error.toString(),
  };
  final text = raw
      .replaceFirst(
          RegExp(r'^(Exception|Bad state|Invalid argument\(s\)): ?'), '')
      .trim();
  return koreanReason(text) ?? fallback;
}

/// 한국어로 적힌 짧은 이유만 돌려준다. 경로·주소·영어 원문이 섞이면 null.
///
/// 서버 함수가 보낸 말도 이것을 거친다. 챗봇과 자동 자막은 받은 말을 그대로
/// 적어서, 서버 주소와 프로젝트 이름이 든 영어 오류가 화면에 떴다(12-26).
String? koreanReason(String? message) {
  final text = message?.trim() ?? '';
  final hasHangul = RegExp(r'[가-힣]').hasMatch(text);
  if (!hasHangul || text.contains('/') || text.length > 80) return null;
  return text;
}

const _network = '인터넷 연결을 확인하고 다시 시도해 주세요.';

/// 폰 저장 공간이 꽉 차서 파일을 못 썼을 때 하는 말(손님 눈 목록 4 '어',
/// 2026-12-24). 전에는 '저장하지 못했어요. 다시 시도해 주세요.' 같은 말이라,
/// 다시 해도 똑같이 실패하는데 까닭을 알 수 없었다.
const diskFullMessage = '폰 저장 공간이 모자라요. 공간을 비우고 다시 시도해 주세요.';

/// 저장 공간이 없어서 난 실패인지. 운영체제가 28번(ENOSPC)으로 알린다.
/// 플러그인을 거친 오류는 번호 없이 글만 오므로 글도 본다. SQLite는 제 말로
/// 알리고, 앞에서 이미 [diskFullMessage]로 바꿔 던진 것도 알아본다.
bool isDiskFullError(Object error) {
  if (error is FileSystemException && error.osError?.errorCode == 28) {
    return true;
  }
  final text = error.toString();
  return text.contains('ENOSPC') ||
      text.contains('No space left on device') ||
      text.contains('database or disk is full') ||
      text.contains(diskFullMessage);
}
