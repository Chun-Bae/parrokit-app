import 'package:cloud_firestore/cloud_firestore.dart';

/// 신고 사유. 저장값(code)은 Firestore 규칙(firestore.rules의 reports)과 같아야 한다.
enum ReportReason {
  /// AI 답에만 쓴다. 사람이 쓴 글은 틀렸다고 신고하지 않는다.
  wrong('wrong', '틀린 내용'),
  spam('spam', '스팸·홍보'),
  abuse('abuse', '욕설·비하·괴롭힘'),
  sexual('sexual', '음란하거나 불쾌한 내용'),
  other('other', '그 밖의 문제');

  const ReportReason(this.code, this.label);
  final String code;
  final String label;

  /// 사람이 쓴 글·댓글·문장에 고르는 사유.
  static const List<ReportReason> forPeople = [spam, abuse, sexual, other];

  /// AI 답에 고르는 사유.
  static const List<ReportReason> forAi = [wrong, abuse, sexual, other];
}

/// 커뮤니티 글·댓글·공유 문장 신고. 예전에는 '신고'를 누르면 "신고가 접수되었습니다."
/// 토스트만 띄우고 아무 데도 남기지 않았다(5차). 이제 reports 컬렉션에
/// 남긴다. 앱은 쓰기만 하고 읽지 않는다. 새 신고는 서버 함수 onReportCreated가
/// 운영자에게 푸시로 알린다.
class CommunityReportRepository {
  CommunityReportRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Future<void> submit({
    required String reporterId,
    required String postId,
    String? commentId,
    required String targetAuthorId,
    required ReportReason reason,
  }) =>
      _firestore.collection('reports').add({
        'reporterId': reporterId,
        'targetType': commentId == null ? 'post' : 'comment',
        'postId': postId,
        if (commentId != null) 'commentId': commentId,
        'targetAuthorId': targetAuthorId,
        'reason': reason.code,
        'createdAt': FieldValue.serverTimestamp(),
      });

  /// 둘러보기 공유 문장 신고(2026-12-15, 애플 1.2). 글이 아니라서 postId 대신
  /// sentenceId를 남긴다(firestore.rules의 reports가 이 모양만 받는다).
  Future<void> submitSentence({
    required String reporterId,
    required String sentenceId,
    required String targetAuthorId,
    required ReportReason reason,
  }) =>
      _firestore.collection('reports').add({
        'reporterId': reporterId,
        'targetType': 'sentence',
        'sentenceId': sentenceId,
        'targetAuthorId': targetAuthorId,
        'reason': reason.code,
        'createdAt': FieldValue.serverTimestamp(),
      });

  /// 만들기 도우미의 답 신고(2026-12-26, Google Play의 AI 콘텐츠 정책).
  ///
  /// 대화는 서버에 남지 않으므로, 운영자가 볼 수 있게 물은 말과 답을 함께
  /// 남긴다. 글쓴이가 없어 targetAuthorId는 빈 글이다. 길이 한도는
  /// firestore.rules의 reports와 같다.
  Future<void> submitAiAnswer({
    required String reporterId,
    required String question,
    required String answer,
    required ReportReason reason,
  }) =>
      _firestore.collection('reports').add({
        'reporterId': reporterId,
        'targetType': 'ai',
        'targetAuthorId': '',
        // 게시판 종류 값 질문글과 헷갈리지 않게 prompt라고 적는다.
        'prompt': _head(question, aiReportQuestionMax),
        'answer': _head(answer, aiReportAnswerMax),
        'reason': reason.code,
        'createdAt': FieldValue.serverTimestamp(),
      });

  /// 앞에서 [max]글자까지. 그림 글자(이모지) 가운데를 자르지 않는다.
  static String _head(String text, int max) {
    if (text.length <= max) return text;
    final splits = (text.codeUnitAt(max - 1) & 0xFC00) == 0xD800;
    return text.substring(0, splits ? max - 1 : max);
  }
}

/// 신고에 담는 물은 말과 답의 길이 한도.
const int aiReportQuestionMax = 2000;
const int aiReportAnswerMax = 4000;
