import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';

void main() {
  const fallback = '저장하지 못했어요.';
  String msg(Object e) => userErrorMessage(e, fallback: fallback);

  test('앱이 한국어로 적은 이유는 그대로 보여준다', () {
    expect(msg(StateError('로컬 파일을 찾을 수 없습니다.')), '로컬 파일을 찾을 수 없습니다.');
    expect(msg(ArgumentError('로그인이 필요합니다.')), '로그인이 필요합니다.');
    expect(msg(Exception('편집할 클립을 찾을 수 없습니다.')), '편집할 클립을 찾을 수 없습니다.');
  });

  test('영어 원문·경로·클래스 이름은 보이지 않고 대신 말을 쓴다', () {
    expect(msg(Exception('Final copy failed')), fallback);
    expect(msg(Exception('입력 mp3 파일이 존재하지 않습니다: /var/mobile/a.mp3')), fallback);
    expect(msg(const FormatException('bad')), fallback);
    expect(msg('x' * 10), fallback);
  });

  test('연결 문제는 연결을 확인하라고 한다', () {
    expect(msg(const SocketException('no route')), contains('인터넷 연결'));
    expect(msg(TimeoutException('t')), contains('인터넷 연결'));
  });

  test('Firebase 오류는 영어 문장 대신 코드에 맞는 안내를 한다', () {
    expect(
        msg(FirebaseAuthException(code: 'user-disabled')), contains('정지된 계정'));
    expect(
        msg(FirebaseAuthException(
            code: 'account-exists-with-different-credential',
            message: 'An account already exists with the same email address')),
        contains('처음 가입한 방법'));
    expect(
        msg(FirebaseAuthException(
            code: 'requires-recent-login',
            message: 'This operation is sensitive')),
        contains('다시 로그인'));
    expect(msg(FirebaseAuthException(code: 'too-many-requests')),
        contains('잠시 뒤'));
    expect(
        msg(FirebaseException(plugin: 'auth', code: 'network-request-failed')),
        contains('인터넷 연결'));
    expect(
        msg(FirebaseException(
            plugin: 'cloud_firestore', code: 'internal', message: 'boom')),
        fallback);
  });

  // 폰이 꽉 찼을 때(손님 눈 목록 4 '어', 12-24). 다시 해도 똑같이 실패하는데
  // '다시 시도해 주세요'만 떴다.
  test('저장 공간이 없어 난 실패는 공간이 모자라다고 한다', () {
    expect(
        msg(const FileSystemException('writeFrom failed', '/data/x.mp4',
            OSError('No space left on device', 28))),
        diskFullMessage);
    // 플러그인을 거치면 번호 없이 글만 온다.
    expect(msg(Exception('java.io.IOException: write failed: ENOSPC')),
        diskFullMessage);
    expect(isDiskFullError(Exception('No space left on device')), isTrue);
    // 클립 정보를 적는 SQLite는 제 말로 알린다('마3', 12-26).
    expect(
        msg(Exception('SqliteException(13): while executing, database or disk '
            'is full, database or disk is full (code 13)')),
        diskFullMessage);
    // 앞에서 이미 바꿔 던진 말도 알아본다.
    expect(isDiskFullError(Exception(diskFullMessage)), isTrue);
  });

  test('다른 파일 오류는 공간 탓으로 돌리지 않는다', () {
    expect(
        msg(const FileSystemException(
            'open failed', '/data/x.mp4', OSError('No such file', 2))),
        fallback);
    expect(isDiskFullError(Exception('boom')), isFalse);
  });

  // 챗봇과 자동 자막은 서버가 보낸 말을 그대로 적어, 주소와 프로젝트 이름이 든
  // 영어 오류가 화면에 떴다(12-26).
  test('서버 말은 한국어로 적힌 짧은 까닭만 쓴다', () {
    expect(koreanReason(' 오늘은 다 썼어요. '), '오늘은 다 썼어요.');
    for (final raw in [
      null,
      '',
      'INTERNAL',
      'Error fetching from https://example.com',
      '모델 projects/x/models/y를 찾을 수 없어요.',
      '가' * 81,
    ]) {
      expect(koreanReason(raw), isNull, reason: '$raw');
    }
  });
}
