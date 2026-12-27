import 'dart:async';

import 'package:parrokit/features/home/dashboard/presentation/learning_hub_text.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/features/collection/shell/presentation/collection_shell_screen.dart';

import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart' show guestAccountId;
import 'package:parrokit/features/home/dashboard/presentation/widgets/today_study_list.dart';

import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

/// 학습 방법을 플레이어 설정에 옮긴다(5차). 예전엔 카드를 골라도 버튼 글자만
/// 바뀌고 같은 보관함으로 가서, 고른 방법이 아무 데도 쓰이지 않았다.
/// 0 따라 말하기: 전체 재생 + 자막 한 줄마다 멈춤(따라 말할 틈).
/// 1 반복 듣기: 구간 재생 + 구간 반복.
/// 플레이어에서 바꾸면 그 값이 다시 기억된다.
Future<void> applyStudyMode(int mode) async {
  AppConfig.playWholeClip = mode == 0; // 따라 말하기는 전체 재생으로 연다
  AppConfig.pauseEachLine = mode == 0;
  AppConfig.loopSegment = mode == 1; // 반복 듣기는 구간을 돌린다
  await AppConfig.saveToPrefs();
}

/// 학습하기 화면. 오늘 할 것 셋과, 영상으로 하는 두 방식.
///
/// 전에는 머리말 두 줄('오늘은 어떻게 학습해 볼까요?'), 방식을 고른 뒤 누르는
/// '영상 고르기' 단추와 그 풀이, 쇼츠 탭·클립 탭으로 가는 줄 둘이 더 있었다.
/// 방식 칸을 누르면 바로 영상을 고르러 가고, 쇼츠와 클립은 아래 탭에 있다
/// (군더더기 덜기, 12-28).
class LearningHubScreen extends StatefulWidget {
  const LearningHubScreen({super.key});

  @override
  State<LearningHubScreen> createState() => _LearningHubScreenState();
}

class _LearningHubScreenState extends State<LearningHubScreen> {
  /// 방식을 적용하고 영상을 고르는 곳(보관함의 클립 탭)을 연다.
  Future<void> _pickVideo(int mode) async {
    await applyStudyMode(mode);
    // 마지막에 본 탭이 아니라 클립 탭을 연다.
    CollectionShellScreen.openTab(CollectionShellScreen.clipTab);
    if (mounted) unawaited(context.push(AppRoutes.collectionPath));
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final background = palette.background;
    final surface = palette.surface;
    final ink = palette.ink;
    final muted = palette.muted;

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: Text(learningHubTitle, style: TextStyle(color: ink)),
        backgroundColor: background,
        foregroundColor: ink,
        surfaceTintColor: background,
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            24, 16, 24, MediaQuery.paddingOf(context).bottom + 120),
        children: [
          TodayStudyList(
            accountId: context.read<UserProvider?>()?.currentUser?.id ??
                guestAccountId,
            language: AppConfig.homeLanguage,
            // 따라 말하기는 홈 무대에서 한다. 홈이 이 답을 받아 켠다.
            onFollow: () => context.pop(true),
            onLanguagePicked: (language) {
              setState(() => AppConfig.homeLanguage = language);
              unawaited(AppConfig.saveToPrefs());
            },
          ),
          Text(learningHubMethodTitle,
              style: context.texts.titleLarge.copyWith(color: ink)),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, constraints) {
            final cards = List.generate(2, (index) {
              return Semantics(
                button: true,
                child: Material(
                  color: surface,
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  child: InkWell(
                    key: ValueKey('study-mode-$index'),
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                    onTap: () => _pickVideo(index),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Icon(
                                  index == 0
                                      ? Icons.record_voice_over_rounded
                                      : Icons.headphones_rounded,
                                  color: ink,
                                  size: 30),
                              const Spacer(),
                              Icon(Icons.arrow_forward_rounded,
                                  color: muted, size: 20),
                            ]),
                            const SizedBox(height: 20),
                            Text(index == 0 ? '따라 말하기' : '반복 듣기',
                                style: context.texts.titleLarge
                                    .copyWith(color: ink)),
                            const SizedBox(height: 6),
                            Text(
                                index == 0
                                    ? '듣고 내 목소리로\n소리 내어 연습해요'
                                    : '좋아하는 구간을\n여러 번 들어요',
                                style: context.texts.bodySmall
                                    .copyWith(color: muted, height: 1.6)),
                          ]),
                    ),
                  ),
                ),
              );
            });
            if (constraints.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3) {
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cards[0],
                    const SizedBox(height: 12),
                    cards[1],
                  ]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 12),
              Expanded(child: cards[1]),
            ]);
          }),
        ],
      ),
    );
  }
}
