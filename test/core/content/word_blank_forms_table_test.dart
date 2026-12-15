// 예문에서 꼴이 바뀐 단어를 찾는 규칙을, 답을 달아 둔 예문으로 잰다(2026-12-12).
//
// `word_blank_matrix_test.dart`는 예문마다 든 단어를 적어 두고 모든 단어를 대
// 본다. 여기는 규칙을 고칠 때 보지 않은 예문들이다 - 꼴바꿈의 갈래마다 여러
// 개씩(영어: 규칙 꼴·불규칙 움직임 말·불규칙 이름·비교급, 일본어: 끝 가나마다·
// 한 단·する·来る·い 꾸미는 말·な 꾸미는 말·가나만 적은 말), 그리고 글자만 겹치는
// 다른 말이 든 예문. 처음 쟀을 때 영어는 122개 가운데 13개를 놓쳤고(비교급·
// 최상급, -oes 복수), 일본어는 強い를 묻는데 勉強する의 強을 비웠다.
//
// 실행: flutter test test/core/content/word_blank_forms_table_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';

/// 뜻이 꾸미는 말인 영어 단어. 게임은 뜻의 꼴로 이것을 알고, 이런 단어만
/// 비교급·최상급을 그 단어의 꼴로 본다.
const _englishAdjectives = {
  'big',
  'happy',
  'nice',
  'large',
  'hot',
  'easy',
  'good',
  'bad',
  'far',
  'little',
  'quick',
};

/// (단어, 그 단어가 꼴이 바뀌어 든 예문)
const _englishFound = [
  // 규칙 꼴.
  ('walk', 'She walked home alone.'), ('stop', 'He stopped the car.'),
  ('plan', 'We are planning a trip.'), ('make', 'She is making dinner.'),
  ('study', 'He studies every night.'), ('study', 'She studied hard.'),
  ('try', 'He tried again.'), ('carry', 'She carries a bag.'),
  ('watch', 'He watches TV.'), ('box', 'Two boxes arrived.'),
  ('city', 'Many cities are crowded.'), ('baby', 'The babies are asleep.'),
  ('big', 'This one is bigger.'), ('big', 'It is the biggest house.'),
  ('happy', 'She looks happier now.'), ('happy', 'He is the happiest boy.'),
  ('nice', 'That is nicer.'), ('large', 'The largest room is here.'),
  ('hot', 'It is hotter today.'), ('easy', 'This is the easiest way.'),
  ('travel', 'They travelled together.'), ('travel', 'He is traveling abroad.'),
  ('die', 'The plant is dying.'), ('lie', 'He was lying.'),
  ('tie', 'She tied the rope.'), ('agree', 'They agreed quickly.'),
  ('see', 'I am seeing a doctor.'), ('play', 'She plays well.'),
  ('enjoy', 'We enjoyed it.'), ('leaf', 'The leaves fell.'),
  ('knife', 'Sharp knives are dangerous.'), ('life', 'Many lives were saved.'),
  ('wolf', 'The wolves howled.'), ('potato', 'I bought potatoes.'),
  ('hero', 'They are heroes.'), ('bus', 'Two buses came.'),
  ('class', 'My classes start early.'), ('dish', 'Wash the dishes.'),
  ('quiz', 'We had two quizzes.'), ('friend', "My friend's house is big."),
  // 불규칙 움직임 말.
  ('go', 'She went home.'),
  ('go', 'He has gone away.'),
  ('buy', 'I bought a car.'),
  ('eat', 'We ate lunch.'),
  ('eat', 'I have eaten already.'),
  ('take', 'She took a photo.'), ('take', 'It was taken yesterday.'),
  ('give', 'He gave me a gift.'), ('give', 'It was given to her.'),
  ('see', 'I saw a bird.'),
  ('see', 'Have you seen it?'),
  ('come', 'He came late.'),
  ('know', 'I knew the answer.'),
  ('know', 'It is well known.'),
  ('think', 'I thought so.'),
  ('bring', 'She brought cake.'),
  ('teach', 'He taught math.'),
  ('catch', 'I caught a cold.'),
  ('find', 'We found it.'),
  ('tell', 'She told me.'),
  ('say', 'He said hello.'),
  ('make', 'I made a cake.'),
  ('write', 'She wrote a letter.'),
  ('write', 'It was written in ink.'),
  ('speak', 'He spoke softly.'), ('speak', 'English is spoken here.'),
  ('break', 'It broke again.'), ('break', 'The glass is broken.'),
  ('choose', 'She chose blue.'),
  ('forget', 'I forgot my keys.'),
  ('forget', 'I have forgotten it.'),
  ('begin', 'It began to rain.'),
  ('begin', 'It has begun.'),
  ('drink', 'He drank water.'),
  ('swim', 'She swam fast.'),
  ('sing', 'They sang loudly.'),
  ('run', 'He ran away.'),
  ('sit', 'She sat down.'),
  ('stand', 'He stood up.'),
  ('understand', 'I understood.'),
  ('feel', 'I felt sick.'),
  ('keep', 'She kept it.'),
  ('leave', 'He left early.'),
  ('meet', 'We met yesterday.'),
  ('pay', 'I paid cash.'),
  ('send', 'She sent a letter.'),
  ('spend', 'He spent money.'),
  ('build', 'They built a house.'),
  ('lose', 'I lost my phone.'),
  ('win', 'We won the game.'),
  ('hold', 'She held my hand.'),
  ('sell', 'He sold his car.'),
  ('hear', 'I heard a noise.'),
  ('sleep', 'She slept well.'),
  ('fall', 'He fell down.'),
  ('fly', 'The bird flew away.'),
  ('grow', 'It grew fast.'),
  ('draw', 'She drew a cat.'),
  ('drive', 'He drove home.'),
  ('ride', 'She rode a bike.'),
  ('rise', 'The sun rose.'),
  ('wear', 'He wore a hat.'),
  ('throw', 'She threw the ball.'),
  ('be', 'She is a doctor.'),
  ('be', 'They were late.'),
  ('have', 'He has a car.'),
  ('have', 'I had a dog.'),
  ('do', 'She does yoga.'),
  ('do', 'He did it.'),
  // 불규칙 이름·꾸미는 말.
  ('child', 'The children are playing.'), ('man', 'Two men came in.'),
  ('woman', 'The women laughed.'), ('foot', 'My feet hurt.'),
  ('tooth', 'Brush your teeth.'), ('mouse', 'The mice ran away.'),
  ('person', 'Many people came.'), ('good', 'This is better.'),
  ('good', 'She is the best.'),
  ('bad', 'It got worse.'),
  ('bad', 'That was the worst day.'),
  ('far', 'He went farther.'),
  ('little', 'I have less time.'),
];

/// (단어, 그 단어가 들어 있지 않은 예문) - 글자만 겹치는 다른 말이 있다.
const _englishAbsent = [
  ('run', 'The runway was long.'),
  ('art', 'We went to a party.'),
  ('be', 'I stayed because of rain.'),
  ('eat', 'The weather is great.'),
  ('go', 'He scored a goal.'),
  ('see', 'It seems fine.'),
  ('do', 'Open the door.'),
  ('have', 'He will shave.'),
  ('man', 'She is my manager.'),
  ('win', 'Open the window.'),
  ('sit', 'Visit the site.'),
  ('know', 'Knowledge is power.'),
  ('car', 'Be careful.'),
  ('car', 'He has a career.'),
  ('cat', 'Check the category.'),
  ('ear', 'I will learn early.'),
  ('end', 'She is my friend.'),
  ('use', 'Go to the museum.'),
  ('use', 'That is useful.'),
  ('play', 'The player scored.'),
  ('teach', 'My teacher is kind.'),
  ('work', 'The worker left.'),
  ('happy', 'Happiness matters.'),
  ('nice', 'He spoke nicely.'),
  ('quick', 'She ran quickly.'),
  ('big', 'He is a bigot.'),
  ('hot', 'We stayed at a hotel.'),
  ('bus', 'He is busy.'),
  ('lie', 'I believe you.'),
  ('tie', 'What a pretty kitten.'),
  ('die', 'She is on a diet.'),
  ('fly', 'A butterfly landed.'),
  ('rise', 'What a surprise.'),
  ('meet', 'We had a meeting.'),
  ('build', 'A tall building stood there.'),
  ('feel', 'My feelings are hurt.'),
  ('good', 'Goodbye, friend.'),
  ('bad', 'He wore a badge.'),
  ('leaf', 'I read a leaflet.'),
  ('life', 'She is a lifeguard.'),
];

/// 가릴 방법이 없어 잘못 찾는 것(알고 둔다): `-ing`로 끝나는 이름.
const _englishKnownWrong = {
  ('meet', 'We had a meeting.'),
  ('build', 'A tall building stood there.'),
};

/// (단어, 그 단어가 꼴이 바뀌어 든 예문)
const _japaneseFound = [
  // く
  ('書く', '手紙を書いた。'), ('書く', '名前を書いてください。'), ('書く', '何も書かない。'),
  ('書く', '毎日日記を書きます。'), ('書く', '漢字が書ける。'), ('書く', '一緒に書こう。'),
  ('聞く', '音楽を聞いている。'), ('聞く', '先生に聞きました。'), ('歩く', '駅まで歩いた。'),
  ('歩く', '毎日歩きます。'), ('話す', '毎日話します。'), ('見る', '昨日見た。'), ('働く', '父は銀行で働いている。'),
  ('着く', '東京に着きました。'),
  // ぐ
  ('泳ぐ', '海で泳いだ。'), ('泳ぐ', 'プールで泳ぎます。'), ('急ぐ', '急いでください。'),
  ('脱ぐ', '靴を脱いでください。'),
  // す
  ('話す', '友達と話した。'), ('話す', '日本語を話します。'), ('話す', '誰にも話さない。'),
  ('貸す', '本を貸してください。'), ('探す', '鍵を探している。'), ('出す', '手紙を出しました。'),
  // つ
  ('待つ', '駅で待っている。'), ('待つ', '少し待ちます。'), ('待つ', 'もう待たない。'),
  ('持つ', 'かばんを持っている。'), ('立つ', '彼は立った。'), ('勝つ', '試合に勝ちました。'),
  // ぬ・ぶ・む
  ('死ぬ', '犬が死んだ。'), ('遊ぶ', '公園で遊んだ。'), ('遊ぶ', '子供と遊びます。'),
  ('呼ぶ', '名前を呼んでください。'), ('飛ぶ', '鳥が飛んでいる。'), ('選ぶ', '好きなものを選びます。'),
  ('読む', '本を読んだ。'),
  ('読む', '新聞を読みます。'),
  ('読む', '漫画は読まない。'),
  ('飲む', '水を飲んでください。'),
  ('飲む', 'コーヒーを飲みます。'),
  ('住む', '東京に住んでいる。'),
  ('休む', '今日は休みます。'),
  // る(다섯 단)
  ('帰る', '家に帰った。'), ('帰る', '早く帰ります。'), ('帰る', 'まだ帰らない。'), ('作る', '料理を作った。'),
  ('作る', 'ケーキを作ります。'), ('乗る', '電車に乗って行く。'), ('走る', '毎朝走っている。'),
  ('分かる', 'やっと分かった。'),
  ('分かる', 'よく分かりません。'),
  ('終わる', '仕事が終わった。'),
  ('始まる', '授業が始まります。'),
  ('売る', '車を売った。'),
  ('取る', '写真を撮ってメモを取った。'),
  ('送る', 'メールを送りました。'),
  // う
  ('買う', '本を買った。'), ('買う', '野菜を買います。'), ('買う', '何も買わない。'), ('会う', '友達に会った。'),
  ('会う', '明日会いましょう。'), ('使う', 'パソコンを使っている。'), ('歌う', '歌を歌います。'),
  ('習う', 'ピアノを習っている。'), ('洗う', '手を洗ってください。'), ('思う', 'そう思います。'),
  ('言う', '彼はそう言った。'), ('笑う', 'みんなが笑った。'), ('手伝う', '母を手伝います。'),
  ('行く', '学校に行った。'), ('行く', '明日行きます。'), ('行く', 'どこにも行かない。'),
  // 한 단
  ('食べる', 'ご飯を食べた。'), ('食べる', '朝ごはんを食べます。'), ('食べる', '肉は食べない。'),
  ('食べる', '何でも食べられる。'), ('見る', '映画を見た。'), ('見る', 'テレビを見ます。'), ('見る', '何も見ない。'),
  ('起きる', '六時に起きた。'), ('起きる', '早く起きます。'), ('寝る', '十時に寝ました。'),
  ('教える', '英語を教えている。'), ('覚える', '単語を覚えました。'), ('忘れる', '名前を忘れた。'),
  ('開ける', '窓を開けてください。'),
  ('閉める', 'ドアを閉めました。'),
  ('出る', '家を出た。'),
  ('着る', '服を着ている。'),
  ('借りる', '本を借りました。'),
  ('答える', '質問に答えてください。'),
  ('考える', 'よく考えます。'),
  ('始める', '勉強を始めた。'), ('決める', '行くことに決めました。'), ('集める', '切手を集めている。'),
  ('調べる', '辞書で調べます。'), ('疲れる', 'とても疲れた。'), ('生まれる', '大阪で生まれました。'),
  // する・来る
  ('勉強する', '毎日勉強している。'), ('勉強する', '昨日勉強した。'), ('勉強する', '日本語を勉強します。'),
  ('勉強する', '全然勉強しない。'), ('運動する', '毎朝運動します。'), ('結婚する', '去年結婚した。'),
  ('散歩する', '公園を散歩している。'), ('練習する', 'ピアノを練習しました。'), ('来る', '友達が来た。'),
  ('来る', '明日来ます。'), ('来る', '誰も来ない。'),
  // い 꾸미는 말
  ('高い', 'この本は高かった。'),
  ('高い', 'あまり高くない。'),
  ('高い', '高くて買えない。'),
  ('新しい', 'この車は新しかった。'),
  ('新しい', '新しくない。'),
  ('大きい', '声が大きかった。'),
  ('小さい', '小さくてかわいい。'),
  ('暑い', '昨日は暑かった。'),
  ('寒い', '今日は寒くない。'),
  ('楽しい', '旅行は楽しかった。'),
  ('難しい', '試験は難しかった。'),
  ('美味しい', 'とても美味しかった。'),
  ('忙しい', '先週は忙しかった。'),
  ('安い', '安くて便利だ。'),
  ('面白い', '映画は面白かった。'), ('早い', '早く起きる。'), ('遅い', '遅くなってすみません。'),
  ('近い', '駅から近くて便利。'), ('強い', '風が強かった。'), ('悪い', '天気が悪かった。'),
  // な 꾸미는 말·이름
  ('静か', '静かな部屋。'), ('静か', '静かにしてください。'), ('元気', '元気な子供。'), ('便利', 'とても便利だ。'),
  ('有名', '有名な人。'), ('学校', '学校に行く。'), ('友達', '友達と遊ぶ。'),
  // 가나만
  ('たべる', 'ごはんをたべた。'), ('わかる', 'やっとわかった。'), ('わかる', 'よくわからない。'),
  ('おいしい', 'とてもおいしかった。'), ('きれい', 'きれいな花。'), ('ありがとう', 'ありがとうございます。'),
  // ~すぎる(너무 ~하다).
  ('高い', 'この服は高すぎる。'), ('強い', '風が強すぎた。'), ('おいしい', 'おいしすぎる。'),
  ('寝る', '今朝は寝すぎた。'), ('見る', 'テレビを見すぎる。'), ('出る', '前に出すぎた。'),
];

/// (단어, 그 단어가 들어 있지 않은 예문) - 같은 한자가 든 다른 말이 있다.
const _japaneseAbsent = [
  ('書く', '書類を出した。'),
  ('書く', '書店に行く。'),
  ('見る', '写真を見せる。'),
  ('見る', '鍵を見つけた。'),
  ('出る', '手紙を出す。'),
  ('食べる', '食堂で会う。'),
  ('食べる', '食事をする。'),
  ('高い', '高校に通う。'),
  ('行く', '銀行に寄る。'),
  ('行く', '行動が早い。'),
  ('話す', '電話をかける。'),
  ('読む', '読書が好きだ。'),
  ('待つ', '期待している。'),
  ('帰る', '来月帰国する。'),
  ('新しい', '新聞を読む。'),
  ('大きい', '大学に入る。'),
  ('大きい', '大人になる。'),
  ('来る', '来週会おう。'),
  ('来る', '将来の夢。'),
  ('会う', '会社に行く。'),
  ('会う', '会議がある。'),
  ('入る', '入口はどこ。'),
  ('立つ', '立派な家。'),
  ('聞く', '新聞を買う。'),
  ('買う', '売買する。'),
  ('作る', '作文を書く。'),
  ('使う', '大使館に行く。'),
  ('思う', '思想の本。'),
  ('言う', '言葉を覚える。'),
  ('歩く', '散歩に行く。'),
  ('飲む', '飲食店で働く。'),
  ('着る', '着物を買う。'),
  ('早い', '早朝に出る。'),
  ('安い', '安全な町。'),
  ('近い', '最近忙しい。'),
  ('強い', '勉強する。'),
  ('楽しい', '音楽を聞く。'),
  ('学校', '学生です。'),
  ('元気', '電気を消す。'),
  ('たべる', 'たくさんある。'),
  // `す`로 끝나는 움직임 말은 '한자+する'로 된 다른 말의 꼴과 글자가 같다(話す와
  // 電話します). 2026-12-13에 고쳤다: 앞부분이 한자 한 글자면 앞에 한자가 붙지
  // 않아야 한다. 때를 나타내는 말(毎日話します)은 붙어도 받는다.
  ('話す', '母に電話しました。'),
  ('出す', '宿題を提出します。'),
  ('表す', '結果を発表した。'),
  ('消す', '問題を解消しない。'),
];

/// 가릴 방법이 없어 잘못 찾는 것(알고 둔다). 지금은 없다.
const _japaneseKnownWrong = <(String, String)>{};

void main() {
  String? english(String word, String text) => blankOutWord(text, word,
      language: '영어', adjective: _englishAdjectives.contains(word));
  String? japanese(String word, String text) =>
      blankOutWord(text, word, language: '일본어');

  test('영어: 꼴이 바뀌어 든 단어를 모두 찾는다', () {
    expect(_englishFound.length, greaterThan(100));
    for (final (word, text) in _englishFound) {
      expect(english(word, text), isNotNull, reason: '$word | $text');
    }
  });

  test('영어: 글자만 겹치는 다른 말은 찾지 않는다', () {
    for (final (word, text) in _englishAbsent) {
      if (_englishKnownWrong.contains((word, text))) continue;
      expect(english(word, text), isNull, reason: '$word | $text');
    }
  });

  test('일본어: 꼴이 바뀌어 든 단어를 모두 찾는다', () {
    expect(_japaneseFound.length, greaterThan(100));
    for (final (word, text) in _japaneseFound) {
      expect(japanese(word, text), isNotNull, reason: '$word | $text');
    }
  });

  test('일본어: 같은 한자가 든 다른 말은 찾지 않는다', () {
    for (final (word, text) in _japaneseAbsent) {
      expect(japanese(word, text), isNull, reason: '$word | $text');
    }
  });

  // 고쳐지면 이 테스트가 깨져서 목록에서 빼라고 알려 준다.
  test('알고 둔 잘못은 아직 그대로다', () {
    for (final (word, text) in _englishKnownWrong) {
      expect(english(word, text), isNotNull, reason: '$word | $text');
    }
    for (final (word, text) in _japaneseKnownWrong) {
      expect(japanese(word, text), isNotNull, reason: '$word | $text');
    }
  });
}
