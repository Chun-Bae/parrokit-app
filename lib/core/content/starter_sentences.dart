import 'package:parrokit/core/content/default_conversation_sentences.dart';

/// 처음 온 사람이 골라 담을 수 있는 첫 문장(사용자 요청 2026-12-25).
///
/// 앱이 문장을 **저절로 넣지는 않는다**(5차 사용자 결정 - 앵무새는 내가 담은
/// 문장만 말한다). 여기 있는 것은 고르기 창에만 나오고, 고른 것만 내 문장이 된다.
/// 공유 문장에서 고르게 하지 않은 까닭: 아직 언어마다 몇 개뿐이라 처음 온 사람이
/// 빈 창을 볼 수 있다.
///
/// 언어마다 같은 차례·같은 뜻이고, 갈래는 보관함의 갈래 칩에 있는 이름을 쓴다.
List<DefaultConversationSentence> starterSentencesFor(String language) => [
      for (final (text, meaning, sound, topic)
          in _starters[language] ?? const <(String, String, String, String)>[])
        DefaultConversationSentence(
          // 담을 때 새 id를 받는다. 창 안에서 고른 것을 가리는 데만 쓴다.
          id: 'starter-$language-$text',
          language: language,
          text: text,
          translation: meaning,
          pronunciation: sound,
          topic: topic,
        ),
    ];

const _starters = <String, List<(String, String, String, String)>>{
  '영어': [
    ('How was your day?', '오늘 하루 어땠어요?', '하우 워즈 유어 데이', '일상'),
    ('Can I get a coffee, please?', '커피 한 잔 주세요.', '캔 아이 겟 어 커피, 플리즈', '카페'),
    ('Could you say that again?', '다시 한번 말해 주실래요?', '쿠쥬 세이 댓 어겐', '일상'),
    ('Where is the restroom?', '화장실이 어디예요?', '웨어 이즈 더 레스트룸', '여행'),
    ('How much is this?', '이거 얼마예요?', '하우 머치 이즈 디스', '여행'),
    ("I'm really happy.", '정말 기뻐요.', '아임 리얼리 해피', '감정'),
    ('Can you help me?', '좀 도와주실래요?', '캔 유 헬프 미', '학교'),
    ("I'll check and let you know.", '확인하고 알려 드릴게요.', '아일 체크 앤 렛 유 노우', '회사'),
  ],
  '일본어': [
    ('今日はどうでしたか？', '오늘 하루 어땠어요?', '쿄오와 도오데시타카', '일상'),
    ('コーヒーを一つください。', '커피 한 잔 주세요.', '코오히이오 히토츠 쿠다사이', '카페'),
    ('もう一度言ってもらえますか？', '다시 한번 말해 주실래요?', '모오 이치도 잇테 모라에마스카', '일상'),
    ('トイレはどこですか？', '화장실이 어디예요?', '토이레와 도코데스카', '여행'),
    ('これはいくらですか？', '이거 얼마예요?', '코레와 이쿠라데스카', '여행'),
    ('本当に嬉しいです。', '정말 기뻐요.', '혼토오니 우레시이데스', '감정'),
    ('ちょっと手伝ってもらえますか？', '좀 도와주실래요?', '춋토 테츠닷테 모라에마스카', '학교'),
    ('確認してお知らせします。', '확인하고 알려 드릴게요.', '카쿠닌시테 오시라세시마스', '회사'),
  ],
  '중국어': [
    (
      '你今天过得怎么样？',
      '오늘 하루 어땠어요?',
      'nǐ jīntiān guò de zěnmeyàng (니 진티엔 궈 더 쩐머양)',
      '일상'
    ),
    (
      '请给我一杯咖啡。',
      '커피 한 잔 주세요.',
      'qǐng gěi wǒ yì bēi kāfēi (칭 게이 워 이 베이 카페이)',
      '카페'
    ),
    (
      '你能再说一遍吗？',
      '다시 한번 말해 주실래요?',
      'nǐ néng zài shuō yí biàn ma (니 넝 짜이 슈어 이 비엔 마)',
      '일상'
    ),
    ('洗手间在哪里？', '화장실이 어디예요?', 'xǐshǒujiān zài nǎlǐ (시셔우지엔 짜이 나리)', '여행'),
    ('这个多少钱？', '이거 얼마예요?', 'zhège duōshao qián (쩌거 뚜어샤오 치엔)', '여행'),
    ('我真的很高兴。', '정말 기뻐요.', 'wǒ zhēn de hěn gāoxìng (워 쩐더 헌 까오싱)', '감정'),
    ('你能帮我一下吗？', '좀 도와주실래요?', 'nǐ néng bāng wǒ yíxià ma (니 넝 빵 워 이샤 마)', '학교'),
    (
      '我确认后告诉您。',
      '확인하고 알려 드릴게요.',
      'wǒ quèrèn hòu gàosu nín (워 취에런 허우 까오쑤 닌)',
      '회사'
    ),
  ],
};
