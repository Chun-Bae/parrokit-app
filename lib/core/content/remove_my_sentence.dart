import 'package:flutter/material.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';

/// 내 문장을 지우고, 지웠다는 말에 '되돌리기'를 붙인다(12-26).
///
/// 보관함 목록·상세와 둘러보기·홈의 저장 단추가 함께 쓴다. 저장 단추는 묻지 않고
/// 바로 빼는데, 다시 누르면 새 문장으로 들어가 연습 기록과 친밀도가 끊겼다.
///
/// 지우지 못하면 던진다. [onRestored]는 되돌린 뒤 화면을 다시 읽을 때 쓴다.
Future<void> removeMySentence(
  ScaffoldMessengerState messenger, {
  required String accountId,
  required DefaultConversationSentence sentence,
  String message = sentenceDeletedMessage,
  bool wasShared = false,
  Future<void> Function()? onRestored,
}) async {
  await MySentenceStore.remove(accountId, sentence.id);
  showUndoToast(
    messenger,
    message,
    undone: wasShared ? sharedSentenceRestoredMessage : undoneMessage,
    onUndo: () async {
      await MySentenceStore.restore(accountId, sentence);
      await onRestored?.call();
    },
  );
}
