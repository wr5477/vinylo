import 'package:flutter/material.dart';

import '../app/i18n.dart';
import '../app/theme.dart';
import '../core/quiz.dart';
import 'quiz_kinds.dart';

/// How each kind's questions are made, in words, to read while trying them out. Only for the maker of
/// the app, so in Korean only. Change it together with the rules in core/quiz.dart.
class QuizRulesView extends StatelessWidget {
  const QuizRulesView({super.key});

  static const _common = [
    ('쓰는 가사 줄', '단어가 3개 이상인 줄만 써요. 후렴처럼 똑같이 반복되는 줄은 한 번만 세요.'),
    ('묻는 단어', '명사, 동사, 형용사, 부사만 물어요. the·you 같은 쉬운 기능어, oh·yeah 같은 추임새, 사람 이름, 욕, 내가 읽는 언어의 단어는 안 물어요. 영어는 3글자, 한국어는 2글자부터예요.'),
    ('난이도 나누기', '그 곡에서 이 유형의 가장 높은 Lv를 기준으로 하 0~45%, 중 30~75%, 상 60~100%예요. 서로 15%씩 겹쳐요.'),
    ('문제가 6개보다 적을 때', '하는 위로, 상은 아래로, 중은 위아래로 똑같이 범위를 넓혀요. 버튼에 적힌 Lv는 넓힌 뒤의 범위예요.'),
    ('Lv를 모를 때', 'Lv가 없는 단어는 문제로 안 내요. 단어장이 없는 언어는 단어 길이로 난이도를 나눠요.'),
    ('문제 고르기', '난이도 범위 안에서 최대 10개를 무작위로 골라요. 되도록 여러 줄에서 골고루 뽑아요.'),
    ('틀렸을 때', '끝에 다시 나와요. 한 문제는 최대 두 번까지 다시 나와요. 점수는 첫 시도만 세요.'),
    ('말해서 채우기', '왼쪽 아래 마이크(빈칸·조립·숙어)는 알아들은 단어만 칩으로 채워요. 처음부터 다시 말하면 다시 채워요. 빈칸 단어의 60% 이상(1~2개면 전부)을 알아들어야 자동으로 채점해요.'),
  ];

  static const _kinds = {
    QuizKind.meaning: [
      ('문제', '단어를 보여주고 뜻을 골라요. 뜻은 이 줄의 번역에 맞는 뜻이에요.'),
      ('Lv', '물어보는 단어의 Lv예요.'),
      ('오답', '같은 노래에 나오는 다른 단어의 뜻이에요. 같은 품사를 먼저 쓰고, 정답과 비슷한 뜻은 빼요. 오답은 늘 3개, 2×2로 놓여요. 숙어도 단어처럼 나와요.'),
    ],
    QuizKind.pairs: [
      ('문제', '단어 4개와 뜻 4개를 짝지어요. 한국어는 사전형(보니 → 보다)으로 보여줘요. 숙어도 섞여요. 최대 10판이에요.'),
      ('Lv', '한 판에 있는 단어들의 가장 낮은 Lv부터 가장 높은 Lv까지예요.'),
      ('중복', '단어가 적은 곡은 같은 단어가 다른 조합으로 또 나와요. 똑같은 판은 두 번 안 나와요.'),
      ('채점', '한 번이라도 잘못 짝지으면 첫 시도 정답으로 안 세요. 판을 끝까지 맞추니 다시 나오지는 않아요.'),
    ],
    QuizKind.blank: [
      ('쓰는 줄', '단어가 3개 이상인 줄이에요. 발음이 단어마다 나뉘지 않는 줄은 빼요.'),
      ('Lv', '빈칸 단어의 Lv예요. 한 단어가 여러 줄에 나오면, 번역에 뜻이 드러나는 줄을 먼저 써요.'),
      ('오답', '같은 노래의 단어예요. 품사가 같고 길이가 비슷한 단어를 먼저 써요. 오답은 하 2개, 중과 상 3개예요. 보기는 최대 4개예요.'),
    ],
    QuizKind.blanks: [
      ('쓰는 줄', '단어가 4개 이상이고, 물어볼 단어가 2개 이상인 줄이에요.'),
      ('Lv', '빈칸 단어 두 개의 평균이에요.'),
      ('오답', '하 1개, 중과 상 2개예요. 보기는 최대 4개예요. 고르는 방법은 빈칸 하나와 같아요.'),
      ('중복', '줄이 모자라면 같은 줄에서 다른 단어를 비워요.'),
    ],
    QuizKind.half: [
      ('쓰는 줄', '단어가 5개 이상이고 번역이 있는 줄이에요.'),
      ('빈칸', '앞 3단어는 보여주고 뒷부분을 비워요. 빈칸은 하 최대 3개, 중과 상 최대 4개예요.'),
      ('Lv', '그 줄에서 가장 어려운 단어 2개의 평균이에요. 쉬운 기능어는 Lv 1로 계산해요.'),
      ('오답', '상에서만 1개 섞어요. 빈칸이 2개뿐인 짧은 줄은 하와 중에도 1개 섞어요.'),
    ],
    QuizKind.build: [
      ('쓰는 줄', '서로 다른 단어가 3개 이상, 전체 7단어 이하이고 번역이 있는 줄이에요.'),
      ('미리 채우기', '하는 4단어부터 첫 단어, 6단어부터 가운데 단어도 채워요. 중은 5단어부터 첫 단어, 7단어면 가운데 단어도 채워요. 상은 6단어부터 첫 단어만 채워요.'),
      ('Lv', '그 줄에서 가장 어려운 단어 2개의 평균이에요.'),
      ('오답', '남는 단어는 없어요. 틀리면 다음에는 뒤쪽 절반만 물어요.'),
    ],
    QuizKind.speak: [
      ('쓰는 줄', '8단어 이하이고, 배우는 언어로만 된 줄이에요. 영어와 한국어만 돼요.'),
      ('Lv', '그 줄에서 가장 어려운 단어 2개의 평균이에요.'),
      ('채점', '기능어(the, I)와 추임새를 뺀 단어 하나만 알아들어도 맞아요. 말하는 중에 버튼을 다시 누르면 바로 채점해요.'),
    ],
    QuizKind.idiom: [
      ('문제', '줄에 든 숙어(get used to, 기대를 걸다)의 단어 2~3개를 비워요. 번역에서 숙어 뜻을 칠해줘요.'),
      ('오답', '보기가 모두 4개가 되게 같은 노래 단어를 섞어요.'),
    ],
    QuizKind.listen: [
      ('문제', '문제가 나오면 줄을 읽어줘요(TTS). 들은 대로 단어를 순서대로 놓아요.'),
      ('쓰는 줄', '뜻 보고 문장 만들기(03 Lv4)와 같아요. 7단어가 넘는 줄은 앞 절반을 채워 줘요.'),
    ],
    QuizKind.echo: [
      ('문제', '문제가 나오면 줄을 읽어줘요(TTS). 처음엔 가사와 번역을 가리고 소리 파형만 보여줘요. "가사 보기"를 누르면 보여요. 듣고 따라 말해요.'),
      ('채점', '기능어(the, I)와 추임새를 뺀 단어 하나만 알아들어도 맞아요. 말하는 중에 버튼을 다시 누르면 바로 채점해요.'),
    ],
    QuizKind.next: [
      ('문제', '앞의 두 줄(추임새만 있는 줄 제외)을 읽어주고, 다음 줄을 2개 중에 골라요. 맞으면 그 줄을 소리 내어 말해요.'),
      ('채점', '고른 줄이 맞아야 해요. 말하기는 한 단어만 알아들어도 돼요.'),
    ],
    QuizKind.listenBlank: [
      ('문제', '문제가 나오면 줄을 읽어줘요(TTS). 빈칸 하나에 들어갈 단어를 4개 중에 골라요. 번역은 답한 뒤에 보여요.'),
      ('오답', '같은 노래에서 첫 글자가 같고 길이가 비슷한 단어를 먼저 써요.'),
    ],
    QuizKind.write: [
      ('문제', '빈칸 하나에 들어갈 단어를 키보드로 써요. 번역이 보여요. "키보드 없이 풀기"를 누르면 글자 칩을 순서대로 눌러요(남는 글자 2개).'),
      ('채점', '대소문자, 문장부호, 아포스트로피, 띄어쓰기는 안 봐요. 오타는 조금 봐줘요(영어 4~7글자 1개, 8글자 이상 2개, 한국어 3음절 이상 1음절). 정답 단어의 다른 형태(복수, -ing, 3인칭 -s. 과거형은 오답 / 한국어 사전형, 다른 어미)도 맞아요. 답한 뒤 가사 속 형태를 보여 줘요.'),
    ],
    QuizKind.dictate: [
      ('문제', '줄을 읽어주고(TTS), 이어진 단어 2~3개를 받아써요. 칩 모드에선 단어 칩을 순서대로 눌러요.'),
      ('채점', '단어마다 단어 쓰기와 같아요. 틀린 단어만 빨갛게 보여요.'),
    ],
    QuizKind.multiBlank: [
      ('문제', '이어진 가사 3줄을 가사 화면처럼 보여 주고, 줄마다 빈칸 하나를 4개 중에 골라요. 지금 줄이 가운데에 크게 보이고, 답하면 다음 줄이 위로 올라와요.'),
      ('채점', '누르자마자 채점해요. 틀리면 정답을 보여 주고 다음 줄로 가요. 3칸 모두 맞아야 정답이고, 아니면 단계 끝에 다시 나와요.'),
      ('배치', '2단계와 3단계의 두 번째 만남(구조)에 1개. 이어진 3줄이 없으면 빈칸 두 개(03 Lv2)로 바뀌어요.'),
    ],
  };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('문제 규칙 보기'))),
        body: ListView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            _card(context, '모든 유형 공통', _common),
            for (final k in quizKindsInOrder) _card(context, quizKindNumbered(k), _kinds[k]!),
          ],
        ),
      );

  Widget _card(BuildContext context, String title, List<(String, String)> rules) {
    final t = context.theme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: t.textPrimary)),
        for (final (name, rule) in rules) ...[
          const SizedBox(height: 12),
          Text(name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.brandInk)),
          const SizedBox(height: 2),
          Text(rule, style: TextStyle(fontSize: 14, height: 21 / 14, color: t.textPrimary)),
        ],
      ]),
    );
  }
}

/// What to look at when giving feedback on the quiz, as its maker listed it. Korean only, like the
/// rules. The song types are a plan: the quiz doesn't sort songs this way yet.
class QuizFeedbackView extends StatelessWidget {
  const QuizFeedbackView({super.key});

  static const title = '피드백할 때 볼 것';

  static const _points = [
    ('저장한 단어와 문장', ['저장한 단어와 문장을 퀴즈에서 어떻게 쓸지']),
    ('소리', ['문장 읽어 주기를 더 넣을지', '노래를 직접 틀어 줄지']),
    ('새로운 유형', ['지금은 듀오링고와 너무 비슷해요', '가사에 맞는 새 유형이 필요해요']),
    ('곡 유형별 문제', ['곡 유형에 따라 문제가 어떻게 나올지 (아래 표)']),
    ('퀴즈 시작할 때', ['처음 들어갈 때 노래를 틀어 줄지', '지금 나오는 가사 위치를 자동으로 보여 줄지']),
  ];

  /// 다음 줄 고르기 is not among today's kinds; the plan still names it.
  static const _nextLine = '다음 줄 고르기 (지금은 없음)';

  static final _types = [
    ('반복 많음', '고유 줄 60% 미만', [
      ('후렴형', 'Espresso', '짧은 줄', [quizKindNumbered(QuizKind.build), _nextLine, quizKindNumbered(QuizKind.echo)]),
      ('훅 랩형', null, '긴 줄', [quizKindNumbered(QuizKind.half), _nextLine, quizKindNumbered(QuizKind.echo)]),
    ]),
    ('반복 적음', '고유 줄 60% 이상', [
      ('서사형', 'Perfect', '짧은 줄', [for (final k in const [QuizKind.build, QuizKind.blank, QuizKind.meaning, QuizKind.pairs]) quizKindNumbered(k)]),
      ('랩형', null, '긴 줄', [for (final k in const [QuizKind.half, QuizKind.blanks, QuizKind.blank, QuizKind.meaning]) quizKindNumbered(k)]),
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final body = TextStyle(fontSize: 14, height: 21 / 14, color: t.textPrimary);
    final small = TextStyle(fontSize: 13, height: 18 / 13, color: t.textSecondary);
    Widget card(List<Widget> children) => Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        );
    Widget head(String text) => Text(text, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: t.textPrimary));
    Widget point(String text) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('•  ', style: body),
            Expanded(child: Text(text, style: body)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Text(title)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          for (final (i, (name, points)) in _points.indexed) card([head('${i + 1}. $name'), for (final p in points) point(p)]),
          card([
            head('곡 유형표 (4번)'),
            const SizedBox(height: 4),
            Text('반복과 줄 길이로 나눠요. 모든 곡은 한 칸에만 들어가요. 짧은 줄은 평균 10단어 미만, 긴 줄은 10단어 이상이에요.', style: small),
            for (final (repeat, share, cells) in _types) ...[
              const SizedBox(height: 16),
              Text('$repeat · $share', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.brandInk)),
              const SizedBox(height: 6),
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (n, (type, song, length, kinds)) in cells.indexed) ...[
                    if (n > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: t.surfaceRaised, borderRadius: BorderRadius.circular(10)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(type, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary)),
                          Text(song == null ? length : '$length · 예: $song', style: small),
                          const SizedBox(height: 6),
                          for (final k in kinds) Text(k, style: TextStyle(fontSize: 13, height: 20 / 13, color: t.textPrimary)),
                        ]),
                      ),
                    ),
                  ],
                ]),
              ),
            ],
            const SizedBox(height: 10),
            point('혼합 언어 곡: 영어만 뽑아서 유형을 정하고, 한국어는 문맥으로만 보여줘요.'),
            point('내용어 50개 미만: 유형은 그대로 두고 단계당 10문제로 줄여요.'),
          ]),
        ],
      ),
    );
  }
}
