import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/auth/sign-in/sign_in_screen.dart';
import 'package:parrokit/features/auth/sign_in_way.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeUserProvider extends ChangeNotifier implements UserProvider {
  @override
  bool get isLoading => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app() => ChangeNotifierProvider<UserProvider>.value(
      value: _FakeUserProvider(),
      child: const MaterialApp(home: SignInScreen()),
    );

void main() {
  testWidgets('이 폰에서 로그아웃한 사람에게 들어왔던 길을 알린다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.textContaining('마지막으로'), findsNothing);

    await saveLastSignInWay('카카오');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('마지막으로 카카오로 로그인했어요.'), findsOneWidget);
  });

  testWidgets('아무 일도 하지 않던 자동 로그인 체크 상자는 없다', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();

    // 값을 어디에도 쓰지 않아서, 꺼도 로그인 상태가 그대로 남았다.
    expect(find.text('자동 로그인'), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
  });

  testWidgets('소셜 로그인 단추마다 이름이 있다(화면 읽기·길게 누르기)', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();

    for (final label in ['구글로 로그인', '카카오로 로그인', '네이버로 로그인', '애플로 로그인']) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      expect(
        find.ancestor(
            of: find.byType(GestureDetector), matching: find.byTooltip(label)),
        findsOneWidget,
        reason: label,
      );
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  // 안드로이드에는 애플 웹 로그인 설정이 없어, 누르면 늘 '마치지 못했어요'였다
  // (안드로이드 점검 12-23).
  testWidgets('안드로이드에는 늘 실패하던 애플 단추가 없다', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();

    for (final label in ['구글로 로그인', '카카오로 로그인', '네이버로 로그인']) {
      expect(find.byTooltip(label), findsOneWidget, reason: label);
    }
    expect(find.byTooltip('애플로 로그인'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  // 글 스타일의 어두운 색이 단추의 흰 글자색을 덮어 파란 바탕에 검은 글이었다(12-20).
  testWidgets("'로그인' 단추 글은 흰색이다", (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();
    final label = find.descendant(
        of: find.byType(ElevatedButton), matching: find.text('로그인'));
    expect(tester.widget<Text>(label).style?.color, Colors.white);
  });

  // 글자 높이(17)만 눌려 자꾸 빗나갔다(12-26).
  testWidgets('비밀번호 찾기와 회원가입은 손가락으로 누를 만큼 크다', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();
    for (final text in ['비밀번호를 잊으셨나요?', '회원가입']) {
      final size = tester.getSize(find.widgetWithText(TextButton, text));
      expect(size.height, greaterThanOrEqualTo(48), reason: text);
      expect(size.width, greaterThanOrEqualTo(48), reason: text);
    }
  });

  // TalkBack이 꾸밈 구분선 '|'를 따로 읽었다(안드로이드 점검 12-20).
  testWidgets("비밀번호 찾기와 회원가입 사이 '|'는 화면 읽기에서 빠진다", (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();
    expect(
      find.ancestor(
          of: find.text('|'), matching: find.byType(ExcludeSemantics)),
      findsWidgets,
    );
  });
}
