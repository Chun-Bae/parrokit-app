import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/content/shared_text_parser.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/shared_text.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:provider/provider.dart';

/// 글 없이 주소만 공유했을 때.
const String sharedTextEmptyMessage = '담을 글이 없어요. 글을 골라 공유해 주세요.';

/// 공유로 글이 오면 문장 추가 창을 그 글로 채워 연다(사용자 요청 2026-12-25).
///
/// 앱 껍데기([child])를 감싼다. 껍데기는 로그인한 뒤에만 뜨므로, 로그인 전에 받은
/// 글은 로그인하고 나서 열린다.
class SharedTextOpener extends StatefulWidget {
  const SharedTextOpener({super.key, required this.child, this.inbox});

  final Widget child;
  final SharedTextInbox? inbox;

  @override
  State<SharedTextOpener> createState() => _SharedTextOpenerState();
}

class _SharedTextOpenerState extends State<SharedTextOpener> {
  late final SharedTextInbox _inbox = widget.inbox ?? SharedTextInbox.instance;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _inbox.addListener(_open);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_inbox.start().then((_) => _open()));
    });
  }

  @override
  void dispose() {
    _inbox.removeListener(_open);
    super.dispose();
  }

  Future<void> _open() async {
    // 창이 떠 있는 사이 또 오면, 닫힌 뒤에 이어서 연다.
    if (_opening || !mounted) return;
    _opening = true;
    try {
      for (var raw = _inbox.take();
          raw != null && mounted;
          raw = mounted ? _inbox.take() : null) {
        await _add(raw);
      }
    } finally {
      _opening = false;
      sharedTextWindowOpen.value = false;
    }
  }

  Future<void> _add(String raw) async {
    final draft = parseSharedText(raw,
        homeLanguage: AppConfig.homeLanguage, maxLength: sentenceMaxLength);
    if (draft == null) {
      showToast(sharedTextEmptyMessage);
      return;
    }
    sharedTextWindowOpen.value = true;
    try {
      final result = await addSentenceFlow(
        context,
        accountId:
            context.read<UserProvider?>()?.currentUser?.id ?? guestAccountId,
        language: draft.language,
        initialText: draft.text,
        initialTranslation: draft.translation,
        initialCut: draft.cut,
      );
      if (result == null) return;
      showToast(sentenceAddedMessage(
          added: result.added,
          updated: result.updated,
          language: result.sentence.language,
          current: AppConfig.homeLanguage));
    } catch (_) {
      showToast(sentenceSaveFailedMessage);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
