// 커뮤니티에 올리기 전에 거치는 문(2026-12-15, 애플 심사 1.2).
//
// 애플은 남이 쓴 글이 보이는 앱에 두 가지를 요구한다.
// 1. 처음 올리기 전에 '불쾌한 글과 괴롭히는 사람은 받아들이지 않는다'는 약관에
//    동의받기. 전에는 아무 물음 없이 바로 올라갔다.
// 2. 불쾌한 글을 거르는 장치. 낱말 목록은 objectionable_text.dart 한 곳에 있다.
//
// 글·투표·질문·댓글·답변·둘러보기 문장 공유가 모두 이 문을 지난다. 자리마다
// 따로 적으면 하나를 빠뜨렸을 때 그 길로만 그냥 올라간다.
//
// 동의는 계정마다 한 번 묻는다. 내 사람 문서의 communityTermsAcceptedAt에 남기고
// 기기에도 적어 둔다(다음부터 서버를 다시 묻지 않으려고). 다른 기기에서도 사람
// 문서를 보고 다시 묻지 않는다.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/app/navigation/push_screen.dart';
import 'package:parrokit/core/shared/legal_links.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/community/shared/domain/objectionable_text.dart';
import 'package:parrokit/features/settings/more/presentation/web_document_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 커뮤니티 약관. 동의 창에서 연다. 더보기·로그인 화면과 같은 글([appTermsUrl]).
const String communityTermsUrl = appTermsUrl;

/// 내 사람 문서(`users/{uid}`)에 동의한 때를 적는 칸. firestore.rules의 서버
/// 전용 칸 목록에 없으므로 주인이 쓸 수 있다.
const String communityTermsAcceptedField = 'communityTermsAcceptedAt';

/// 커뮤니티 약속에 동의했는지 기억하는 곳.
class CommunityTermsStore {
  CommunityTermsStore({FirebaseFirestore? firestore}) : _firestore = firestore;

  /// 언제나 '동의했다'고 답하는 것. 글쓰기 화면 테스트가 동의 창에 막히지
  /// 않게 test/flutter_test_config.dart가 끼운다.
  @visibleForTesting
  factory CommunityTermsStore.acceptedForTests() = _AcceptedTermsStore;

  final FirebaseFirestore? _firestore;

  /// 테스트에서 바꿔 끼우는 자리. 비우면 실제 Firestore를 쓴다.
  @visibleForTesting
  static CommunityTermsStore? debugOverride;

  static CommunityTermsStore? _real;
  static CommunityTermsStore get instance =>
      debugOverride ?? (_real ??= CommunityTermsStore());

  /// Firebase가 준비되지 않은 곳에서 만들기만 해도 넘어지지 않게 늦게 연다.
  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  static String _key(String uid) => 'community.termsAcceptedAt.$uid';

  /// 이 계정이 동의했는지. 기기에 없으면 내 사람 문서를 본다.
  ///
  /// 사람 문서를 못 읽으면 동의하지 않은 것으로 본다 - 한 번 더 묻는 쪽이
  /// 묻지 않고 올리는 쪽보다 낫다.
  Future<bool> hasAccepted(String uid) async {
    if (uid.isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(_key(uid))) return true;
    try {
      // 오래 걸리면 묻는 쪽으로 간다(읽는 동안은 올리기를 막고 있다).
      final doc = await _db
          .collection('users')
          .doc(uid)
          .get()
          .timeout(const Duration(seconds: 5));
      final at = doc.data()?[communityTermsAcceptedField];
      if (at == null) return false;
      await prefs.setString(_key(uid), _stamp(at));
      return true;
    } catch (e) {
      AppLogger.w('[CommunityTerms] 동의 여부를 읽지 못함: $e');
      return false;
    }
  }

  /// 동의를 남긴다. 서버에 못 적어도 기기에는 남긴다 - 방금 동의한 사람에게
  /// 같은 창을 또 띄우지 않으려고. 다른 기기에서는 한 번 더 물을 수 있다.
  Future<void> accept(String uid) async {
    if (uid.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(uid), DateTime.now().toIso8601String());
    try {
      // 인터넷이 없으면 이어질 때까지 끝나지 않는다. 적을 것은 기기에 쌓여 있다가
      // 나중에 가므로 오래 기다리지 않는다.
      await _db.collection('users').doc(uid).set(
        {communityTermsAcceptedField: FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      ).timeout(const Duration(seconds: 3));
    } catch (e) {
      AppLogger.w('[CommunityTerms] 동의를 서버에 적지 못함: $e');
    }
  }

  static String _stamp(Object at) =>
      at is Timestamp ? at.toDate().toIso8601String() : '$at';
}

class _AcceptedTermsStore extends CommunityTermsStore {
  _AcceptedTermsStore() : super();

  @override
  Future<bool> hasAccepted(String uid) async => true;

  @override
  Future<void> accept(String uid) async {}
}

/// 커뮤니티에 올리기 전에 부른다. 올려도 되면 true.
///
/// 1. [texts]에 거를 말이 있으면 [onBlocked](없으면 토스트)로 알리고 false
/// 2. 이 계정이 아직 약속에 동의하지 않았으면 동의 창을 띄운다. 동의하면 true
///
/// 거르기를 먼저 한다. 어차피 못 올릴 글로 동의부터 받을 까닭이 없다.
Future<bool> passCommunityWriteGate(
  BuildContext context, {
  required String uid,
  required Iterable<String?> texts,
  void Function(String message)? onBlocked,
}) async {
  if (hasObjectionableText(texts)) {
    (onBlocked ?? showToast)(objectionableTextMessage);
    return false;
  }
  return ensureCommunityTermsAccepted(context, uid: uid);
}

/// 동의 여부를 읽는 중인지.
///
/// 처음 한 번은 서버를 읽는데, 그동안 올리기 단추가 아직 켜져 있어서 두 번
/// 누르면 같은 글이 두 번 올라갈 수 있다. 읽는 중에 또 부르면 false로 돌려보낸다.
/// 창이 떠 있는 동안은 막지 않는다 - 창이 뒤를 덮고, 창이 닫히지 않은 채
/// 사라지면 이 표시가 영영 남아 아무것도 못 올리게 된다.
bool _checkingTerms = false;

/// 동의했으면 바로 true. 아니면 창을 띄워 묻고, 동의하면 남기고 true.
Future<bool> ensureCommunityTermsAccepted(
  BuildContext context, {
  required String uid,
}) async {
  if (_checkingTerms) return false;
  final store = CommunityTermsStore.instance;
  final bool accepted;
  _checkingTerms = true;
  try {
    accepted = await store.hasAccepted(uid);
  } finally {
    _checkingTerms = false;
  }
  if (accepted) return true;
  if (!context.mounted) return false;
  final agreed = await showCommunityTermsDialog(context);
  if (agreed != true) return false;
  await store.accept(uid);
  return true;
}

/// 커뮤니티 약속 창. 동의하면 true, 닫으면 null·false.
Future<bool?> showCommunityTermsDialog(BuildContext context) =>
    showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const ValueKey('community-terms-dialog'),
        title: const Text('커뮤니티 약속'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('욕설·비하·음란물 같은 불쾌한 글과 남을 괴롭히는 사람은 받아들이지 않아요. '
                '이런 글은 지우고, 쓴 사람은 이용을 막아요.'),
            const SizedBox(height: 4),
            TextButton(
              key: const ValueKey('community-terms-open'),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => pushAppScreen(
                dialogContext,
                const WebDocumentScreen(title: '이용 약관', url: communityTermsUrl),
              ),
              child: const Text('이용 약관 보기'),
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('community-terms-cancel'),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('취소'),
          ),
          FilledButton(
            key: const ValueKey('community-terms-agree'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('동의하고 올리기'),
          ),
        ],
      ),
    );
