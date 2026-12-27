// 문장을 공유할 때 보낼 글(안드로이드 점검 110번, 12-21).
//
// 빈 발음도 줄을 차지해 뜻 다음에 빈 줄이 하나 더 들어갔다. 안드로이드 공유 창
// 미리 보기에서 봤고, 아이폰도 같은 글을 보낸다.
//
// 실행: flutter test test/features/collection/sentence_share_text_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/utils/study_share.dart';

void main() {
  test('빈 발음은 줄을 차지하지 않는다', () {
    expect(
      sentenceShareText(
        text: 'Maybe you should ask her about it.',
        translation: '그 부분은 그녀에게 물어보는 게 좋겠어요.',
        pronunciation: '',
        author: '봄배',
      ),
      'Maybe you should ask her about it.\n'
      '그 부분은 그녀에게 물어보는 게 좋겠어요.\n'
      'by 봄배\n'
      '\n'
      'Parrokit에서 함께 연습해요.',
    );
  });

  test('다 있으면 원문·뜻·발음·작성자 차례로 잇는다', () {
    expect(
      sentenceShareText(
        text: 'Konnichiwa',
        translation: '안녕하세요',
        pronunciation: '곤니치와',
        author: '',
      ),
      'Konnichiwa\n안녕하세요\n곤니치와\n\nParrokit에서 함께 연습해요.',
    );
  });

  test('단어는 뜻·발음과 첫 예문을 함께 보낸다', () {
    expect(
      wordShareText(MyWord(
        id: 'a',
        language: '일본어',
        word: '旅行',
        meaning: '여행',
        examples: const [
          WordExample(text: '夏休みに旅行します。', translation: '여름 방학에 여행합니다.'),
          WordExample(text: '旅行が好きです。'),
        ],
      )),
      '旅行\n여행\n\n夏休みに旅行します。\n여름 방학에 여행합니다.\n\nParrokit에서 함께 연습해요.',
    );
  });
}
