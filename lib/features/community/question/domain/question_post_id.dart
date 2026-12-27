import 'dart:math';

import 'package:parrokit/core/shared/utils/request_id.dart';

/// 질문 글 id를 들고 있는 작은 그릇. 서버가 장부 키(`question_{id}`)로 쓴다.
///
/// 왜 필요한가(6차 반복 55): 전에는 **등록을 누를 때마다 새 id를 만들었다**
/// (`AddQuestionUseCase`가 `generatePostId()`를 불렀다). 그래서 호출이 시간
/// 초과로 끊겼는데 서버에서는 이미 글이 올라가고 크래커가 깎인 경우, 사용자가
/// 다시 누르면 **다른 키로 가서 크래커가 두 번 깎이고 질문이 둘 올라갔다.**
/// 서버의 멱등 장치(`existing.exists` → `already-exists`)가 아무 일도 하지 않았다.
///
/// 환전에서 똑같은 것을 고쳤다(`ExchangeRequestId`, 6차 반복 44). 규칙도 같다.
/// - **같은 질문**(제목·본문·걸 크래커가 같다)이면 같은 id를 다시 준다 → 서버가 거른다
/// - **고쳐 쓴 질문**이거나 한 번 올라간 뒤([clear])면 새 id를 준다
class QuestionPostId {
  QuestionPostId({Random? random}) : _random = random ?? Random();

  final Random _random;
  String? _id;
  String? _title;
  String? _content;
  int? _rewardCrackers;

  /// 이번에 쓸 id. 같은 질문이면 지난 값을 그대로 준다.
  String of({
    required String title,
    required String content,
    required int rewardCrackers,
  }) {
    if (_id == null ||
        _title != title ||
        _content != content ||
        _rewardCrackers != rewardCrackers) {
      // 꼴은 request_id.dart 한 곳에서 만든다(정리 잡 반복 124). 전에는 그
      // 식(앞머리+µs+난수)을 여기 손으로 또 적어 두고 있었다.
      _id = newLedgerRequestId('q', random: _random);
      _title = title;
      _content = content;
      _rewardCrackers = rewardCrackers;
    }
    return _id!;
  }

  /// 올리기를 시작한 질문의 id. 아직이면 null.
  String? get current => _id;

  /// 올리다 앱이 닫힌 질문을 다시 채울 때 그 id도 되살린다. 서버에는 이미
  /// 올라갔을 수 있어, 새 id로 가면 크래커가 두 번 깎인다.
  void restore(
    String id, {
    required String title,
    required String content,
    required int rewardCrackers,
  }) {
    _id = id;
    _title = title;
    _content = content;
    _rewardCrackers = rewardCrackers;
  }

  /// 질문이 올라갔다. 다음에는 새 id를 만든다.
  void clear() {
    _id = null;
    _title = null;
    _content = null;
    _rewardCrackers = null;
  }
}
