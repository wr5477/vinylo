import 'dart:convert';

import 'package:flutter/material.dart' hide Route;
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../app/account.dart';
import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/platform_services.dart';
import '../app/screen_tracker.dart';
import '../app/theme.dart';
import '../core/models.dart';
import '../core/demo_song.dart';
import 'components.dart';
import 'conquer/conquer_celebration.dart';
import 'gallery.dart' show galleryEntries;
import 'gallery/gallery_styles.dart' show ConqueredPoster;
import 'gemini_key_guide_graphic.dart';
import 'music_service_picker.dart';
import 'onboarding/mini_quiz.dart';
import 'onboarding/onboarding_widgets.dart';
import 'share_image.dart';

/// The first-run flow (QA #95): start, direction and level, artists, music app, a demo song with
/// its notes, three questions, the first conquered song, where the user heard of Vinylo, the streak
/// goal, the daily reminder, home. All of it works offline and without a key; the key is asked for
/// when the first own song is added (onboarding/key_flow.dart). Finishing sets
/// [AppSettings.hasOnboarded].
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key});
  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  static const _total = 8;
  final _nav = GlobalKey<NavigatorState>();
  final _screens = ScreenTracker.instance.observer();

  /// A phone that is not in Korean: K-pop comes first, and the app starts in a language it has.
  late final bool _foreign;
  late bool _korean;
  int? _level;
  final _artists = <String>{};
  int _reminder = 21 * 60;

  @override
  void initState() {
    super.initState();
    final phone = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    _foreign = phone != 'ko';
    _korean = _foreign;
    if (_foreign) {
      final model = context.readModel;
      WidgetsBinding.instance.addPostFrameCallback((_) => model.setLanguage(const ['zh', 'ja', 'es', 'tr'].contains(phone) ? phone : 'en'));
    }
  }

  MaterialPageRoute<void> _route(String name, WidgetBuilder page) => MaterialPageRoute(settings: ScreenTracker.named('onboarding_$name'), builder: page);

  void _push(String name, WidgetBuilder page) => _nav.currentState!.push(_route(name, page));

  void _back() => _nav.currentState!.maybePop();

  void _finish() {
    final model = context.readModel;
    model.track('onboarding_done', {
      'direction': _korean ? 'ko_en' : 'en_ko',
      'level': _level ?? 0,
      'artists': _artists.length,
      'demo': model.collection.songs.any((s) => s.sourceProvider == DemoSong.provider) ? 'yes' : 'no',
      'referral': model.settings.referral ?? '',
      'reminder': model.settings.reminderAt == null ? 'no' : 'yes',
    });
    model.updateSettings((s) => s.hasOnboarded = true);
    // The example song stays in onboarding only: the collection starts empty (Jun, 2026-12-23).
    for (final song in [...model.collection.songs.where((s) => s.sourceProvider == DemoSong.provider)]) {
      model.deleteSong(song.id, keepPhrases: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Navigator(
        key: _nav,
        observers: [_screens],
        onGenerateRoute: (_) => _route('start', (_) => OnboardingStart(onNext: () => _push('app_language', _appLanguage))),
      ),
    );
  }

  // ── Questions ──

  /// 앱 언어 (2026-12-27, a frame for now): what the app and the explanations are in. Picking
  /// it suggests the other language to learn: Korean speakers English songs, others K-pop.
  Widget _appLanguage(BuildContext _) => Builder(builder: (context) {
        final model = context.model;
        final now = model.settings.uiLanguage;
        return OnboardingQuestion(
          step: 1,
          total: _total,
          title: tr('어떤 언어로 앱을 쓸래요?'),
          onBack: _back,
          onSkip: () => _push('direction', _direction),
          footer: PrimaryButton(tr('다음'), onPressed: () => _push('direction', _direction)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final l in Language.uiLanguages)
              ChoiceCard(
                title: l.nativeName,
                selected: now == l.code,
                onTap: () {
                  model.setLanguage(l.code);
                  setState(() => _korean = l.code != 'ko');
                },
              ),
          ]),
        );
      });

  Widget _direction(BuildContext _) => StatefulBuilder(builder: (context, set) {
        void next() {
          final model = context.readModel;
          // The app's language was picked on the step before; this one is only the songs' (2026-12-27).
          if (model.settings.studiesKorean != _korean) _artists.clear();
          model.updateSettings((s) => s
            ..studiesKorean = _korean
            ..readingLevel = _level
            ..showReading = _level == 1);
          _push(
            'artists',
            (_) => _Artists(
              korean: _korean,
              picked: _artists,
              onBack: _back,
              onNext: _musicApp,
              onSkip: () {
                _artists.clear();
                _musicApp();
              },
            ),
          );
        }

        final english = ChoiceCard(
          leading: const DirectionBadge(from: 'EN', to: '한'),
          title: tr('영어'),
          subtitle: tr('영어 노래를 추천해요'),
          selected: !_korean,
          onTap: () => set(() => _korean = false),
        );
        final korean = ChoiceCard(
          leading: const DirectionBadge(from: '한', to: 'EN'),
          title: tr('한국어'),
          subtitle: tr('한국 노래를 추천해요'),
          selected: _korean,
          onTap: () => set(() => _korean = true),
        );
        return OnboardingQuestion(
          step: 2,
          total: _total,
          title: tr('어떤 언어를 배울래요?'),
          onBack: _back,
          onSkip: () {
            _level = null;
            next();
          },
          footer: PrimaryButton(tr('다음'), onPressed: next),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_foreign) ...[korean, english] else ...[english, korean],
            const SizedBox(height: 18),
            LevelChips(
              title: _korean ? tr('한국어 가사, 얼마나 읽혀요?') : tr('영어 가사, 얼마나 읽혀요?'),
              selected: _level,
              onPick: (l) => set(() => _level = l),
            ),
          ]),
        );
      });

  void _musicApp() {
    context.readModel.updateSettings((s) => s.favoriteArtists = _artists.toList());
    _push('music_app', (context) {
      final model = context.model;
      return OnboardingQuestion(
        step: 4,
        total: _total,
        title: tr('어떤 음악 앱으로 노래를 들으세요?'),
        subtitle: tr('앨범을 누르면 이 앱에서 노래를 틀어요'),
        onBack: _back,
        onSkip: () {
          model.setMusicService(null);
          _startDemo();
        },
        footer: PrimaryButton(tr('다음'), onPressed: model.musicService == null ? null : _startDemo),
        child: MusicServiceChooser(value: model.musicService, onChanged: model.setMusicService),
      );
    });
  }

  // ── The demo song ──

  Future<void> _startDemo() async {
    final demo = DemoSong.fromJson(jsonDecode(await rootBundle.loadString('assets/onboarding/demo_${_korean ? 'ko' : 'en'}.json')) as Map<String, dynamic>);
    if (!mounted) return;
    _push('demo', (_) => _DemoPage(demo: demo, onBack: _back, onSkip: _goal, onQuiz: (saved) => _quiz(demo, saved)));
  }

  void _quiz(DemoSong demo, bool saved) => _push(
        'quiz',
        (_) => Scaffold(
          body: SafeArea(
            child: Column(children: [
              OnboardingHeader(step: 6, total: _total, onBack: _back, onSkip: _goal),
              Expanded(child: MiniQuiz(demo: demo, onDone: (right) => _conquered(demo, saved, right))),
            ]),
          ),
        ),
      );

  void _conquered(DemoSong demo, bool saved, int right) {
    final model = context.readModel;
    final id = model.addDemoSong(demo, saved: saved);
    final entry = galleryEntries(model).firstWhere((e) => e.songID == id);
    // No way back into the quiz: the song is already conquered.
    _nav.currentState!.pushAndRemoveUntil(
      _route(
        'conquered',
        (context) => ConquerCelebration(
          entry: entry,
          first: true,
          subtitle: tr('{0}문제 중 {1}개를 한 번에 맞혔어요', [demo.quiz.length, right]),
          onShare: () => showStoryShare(context, ConqueredPoster(entry)),
          onContinue: _referral,
        ),
      ),
      (_) => false,
    );
  }

  // ── After it ──

  void _referral() => _push(
        'referral',
        (context) => OnboardingQuestion(
          step: 6,
          total: _total,
          title: tr('Vinylo를 어디서 알게 됐어요?'),
          onBack: _back,
          onSkip: _goal,
          child: ReferralGrid(
            selected: context.model.settings.referral,
            onPick: (r) {
              context.readModel.updateSettings((s) => s.referral = r);
              _goal();
            },
          ),
        ),
      );

  void _goal() => _push('streak_goal', (context) {
        final model = context.model;
        return OnboardingQuestion(
          step: 7,
          total: _total,
          title: tr('며칠 연속으로 공부해 볼까요?'),
          subtitle: tr('퀴즈 한 단계를 통과하면 하루가 채워져요'),
          onBack: _back,
          onSkip: _notify,
          footer: PrimaryButton(tr('다음'), onPressed: model.wallet.streakGoal == null ? null : _notify),
          child: StreakGoalPicker(selected: model.wallet.streakGoal, onPick: model.setStreakGoal),
        );
      });

  void _notify() => _push(
        'reminder',
        (_) => StatefulBuilder(
          builder: (context, set) => OnboardingQuestion(
            step: 8,
            total: _total,
            title: tr('하루 한 번, 공부할 시간을 알려드릴까요?'),
            onBack: _back,
            footer: Column(mainAxisSize: MainAxisSize.min, children: [
              PrimaryButton(tr('좋아요'), onPressed: () async {
                // Refused or not, the app opens: the reminder can be turned on later in the settings.
                await context.readModel.setReminder(_reminder);
                if (mounted) _finish();
              }),
              TextButton(
                onPressed: _finish,
                child: Text(tr('나중에 할게요'), style: TextStyle(fontSize: 15, color: context.theme.textTertiary)),
              ),
            ]),
            child: NotificationPrePrompt(
              time: clockText(_reminder),
              onTime: () async {
                final at = await pickReminderTime(context, _reminder);
                if (at != null) set(() => _reminder = at);
              },
            ),
          ),
        ),
      );
}

/// 1260 → "21:00".
String clockText(int minutes) => '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';

/// The clock for the daily reminder, in minutes past midnight.
Future<int?> pickReminderTime(BuildContext context, int minutes) async {
  final at = await showTimePicker(context: context, initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60));
  return at == null ? null : at.hour * 60 + at.minute;
}

/// The artists the user likes, for the suggestions: covers to tap, and a search that can add others.
class _Artists extends StatefulWidget {
  final bool korean;
  final Set<String> picked;
  final VoidCallback onBack, onNext, onSkip;
  const _Artists({required this.korean, required this.picked, required this.onBack, required this.onNext, required this.onSkip});

  @override
  State<_Artists> createState() => _ArtistsState();
}

class _ArtistsState extends State<_Artists> {
  final _query = TextEditingController();
  final _own = <ArtistPick>[];
  List<ArtistPick> _all = const [];

  @override
  void initState() {
    super.initState();
    rootBundle.loadString('assets/onboarding/artists.json').then((s) {
      final list = (jsonDecode(s) as Map)[widget.korean ? 'ko' : 'en'] as List;
      if (mounted) setState(() => _all = [for (final a in list) ArtistPick(a['name'] as String, art: a['art'] as String?)]);
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim();
    final shown = [for (final a in [..._own, ..._all]) if (a.name.toLowerCase().contains(q.toLowerCase())) a];
    final known = shown.any((a) => a.name.toLowerCase() == q.toLowerCase());
    return OnboardingQuestion(
      step: 3,
      total: _OnboardingFlowState._total,
      title: tr('좋아하는 가수를 골라주세요'),
      subtitle: tr('어울리는 노래를 추천해 드릴게요'),
      ownScroll: true,
      onBack: widget.onBack,
      onSkip: widget.onSkip,
      footer: PickCountButton(count: widget.picked.length, onNext: widget.onNext),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ArtistSearchField(controller: _query, onChanged: (_) => setState(() {})),
        if (q.isNotEmpty && !known)
          ChoiceCard(
            leading: Icon(Icons.add_rounded, color: context.theme.brandInk),
            title: tr('{0} 추가하기', [q]),
            onTap: () => setState(() {
              _own.insert(0, ArtistPick(q));
              widget.picked.add(q);
              _query.clear();
            }),
          ),
        Expanded(
          child: ArtistGrid(
            artists: shown,
            picked: widget.picked,
            onToggle: (n) => setState(() => widget.picked.contains(n) ? widget.picked.remove(n) : widget.picked.add(n)),
          ),
        ),
      ]),
    );
  }
}

/// The demo song's lyrics with one line to tap, its notes in a sheet, then on to the questions.
class _DemoPage extends StatefulWidget {
  final DemoSong demo;
  final VoidCallback onBack, onSkip;
  final ValueChanged<bool> onQuiz;
  const _DemoPage({required this.demo, required this.onBack, required this.onSkip, required this.onQuiz});

  @override
  State<_DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<_DemoPage> {
  bool _seen = false, _saved = false;

  Future<void> _openLine() async {
    final demo = widget.demo;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      // Some of the page stays in sight, to tap the sheet away.
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      backgroundColor: context.theme.surfaceRaised,
      builder: (_) => StatefulBuilder(
        builder: (_, set) => DemoDetailSheet(
          line: demo.lines[demo.spotlight],
          notes: demo.notes,
          saved: _saved,
          onSave: () {
            Haptics.light();
            set(() => _saved = !_saved);
          },
        ),
      ),
    );
    if (mounted) setState(() => _seen = true);
  }

  @override
  Widget build(BuildContext context) {
    final demo = widget.demo;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          OnboardingHeader(step: 5, total: _OnboardingFlowState._total, onBack: widget.onBack, onSkip: widget.onSkip),
          Expanded(
            child: DemoLyricsView(
              title: demo.title,
              artist: demo.artist,
              lines: demo.lines,
              spotlight: demo.spotlight,
              coach: _seen ? null : '이 줄을 눌러보세요',
              showReading: context.model.settings.showReading,
              onTapLine: (i) {
                if (i == demo.spotlight) _openLine();
              },
            ),
          ),
          if (_seen)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: PrimaryButton(tr('3문제 풀고 첫 곡 정복하기'), onPressed: () => widget.onQuiz(_saved)),
            ),
        ]),
      ),
    );
  }
}

// ─────────────── Start ───────────────

class OnboardingStart extends StatefulWidget {
  final VoidCallback onNext;
  const OnboardingStart({super.key, required this.onNext});
  @override
  State<OnboardingStart> createState() => _OnboardingStartState();
}

class _OnboardingStartState extends State<OnboardingStart> {
  bool _busy = false;

  /// "이미 계정이 있어요" was tapped: the sign-in buttons show.
  bool _account = false;

  Future<void> _signIn(Future<void> Function() signIn) async {
    setState(() => _busy = true);
    final model = context.readModel;
    try {
      await signIn();
      if (mounted && model.account != null) widget.onNext();
    } on GoogleSignInException catch (e) {
      if (mounted) showMessage(context, tr('Google 로그인에 실패했어요: {0}', [e.description ?? e.code.name]));
    } on SignInWithAppleException catch (e) {
      if (mounted) showMessage(context, tr('Apple 로그인에 실패했어요: {0}', ['$e']));
    } on AccountApiException catch (e) {
      if (mounted) showMessage(context, tr('로그인하지 못했어요: {0}', ['$e']));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final model = context.model;
    final dark = t.isDark;
    // Figma: the first button is filled (black on light, white on dark), the second outlined.
    final filled = ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(dark ? Colors.white : const Color(0xFF1B1C1F)),
      foregroundColor: WidgetStatePropertyAll(dark ? Colors.black : Colors.white),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
    );
    final outlined = ButtonStyle(
      foregroundColor: WidgetStatePropertyAll(t.textPrimary),
      side: WidgetStatePropertyAll(BorderSide(color: t.textPrimary)),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
      textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
    );
    final buttons = <Widget>[
      if (model.appleAvailable)
        FilledButton.icon(
          onPressed: _busy ? null : () => _signIn(model.signInApple),
          style: filled,
          icon: const Icon(Icons.apple, size: 22),
          label: Text(tr('Apple로 시작하기')),
        ),
      if (model.googleAvailable)
        (model.appleAvailable ? OutlinedButton.icon : FilledButton.icon)(
          onPressed: _busy ? null : () => _signIn(model.signInGoogle),
          style: model.appleAvailable ? outlined : filled,
          icon: const _GoogleMark(),
          label: Text(tr('Google로 시작하기')),
        ),
    ];
    return Scaffold(
      backgroundColor: dark ? Colors.black : Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                const Spacer(flex: 3),
                ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Image.asset('assets/brand/app_icon.png', width: 96, height: 96, semanticLabel: 'Vinylo'),
                ),
                const SizedBox(height: 28),
                Text(
                  'Vinylo',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w500, letterSpacing: -0.4, color: t.textPrimary),
                ),
                const SizedBox(height: 10),
                Text(tr('좋아하는 노래로 언어 공부'), style: TextStyle(fontSize: 15, color: t.textSecondary)),
                const Spacer(flex: 4),
                if (_account) for (final b in buttons) ...[b, const SizedBox(height: 10)],
                // An account is never asked for first: the songs come before it.
                if (!_account) FilledButton(onPressed: widget.onNext, style: filled, child: Text(tr('시작하기'))),
                if (buttons.isNotEmpty)
                  TextButton(
                    onPressed: _busy ? null : (_account ? widget.onNext : () => setState(() => _account = true)),
                    style: TextButton.styleFrom(foregroundColor: t.textSecondary),
                    child: Text(_account ? tr('로그인 없이 시작하기') : tr('이미 계정이 있어요')),
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The Google "G" in its four colours.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();
  @override
  Widget build(BuildContext context) => SizedBox(width: 20, height: 20, child: CustomPaint(painter: _GooglePainter()));
}

class _GooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.2;
    final rect = Rect.fromCircle(center: Offset(s / 2, s / 2), radius: s / 2 - stroke / 2);
    Paint p(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    const deg = 3.14159265 / 180;
    canvas.drawArc(rect, -40 * deg, -100 * deg, false, p(const Color(0xFFEA4335)));
    canvas.drawArc(rect, -140 * deg, -90 * deg, false, p(const Color(0xFFFBBC05)));
    canvas.drawArc(rect, 130 * deg, -90 * deg, false, p(const Color(0xFF34A853)));
    canvas.drawArc(rect, 40 * deg, -40 * deg, false, p(const Color(0xFF4285F4)));
    canvas.drawRect(Rect.fromLTWH(s / 2, s / 2 - stroke / 2, s / 2, stroke), Paint()..color = const Color(0xFF4285F4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─────────────── The key guide (Figma 00-2; also in the settings) ───────────────

class _Step extends StatelessWidget {
  final String title;
  final List<Widget> body;
  final Widget? primary;
  final Widget? secondary;

  /// 하단 CTA 영역에 배경색 박스를 깔아요. 박스는 버튼 위 10px부터 화면 맨 아래까지라
  /// 스크롤한 내용이 버튼과 겹치지 않고 그 위에서 잘려요.
  final bool solidFooter;

  /// Inside a screen with its own header: no app bar.
  final bool embedded;
  const _Step({required this.title, this.body = const [], this.primary, this.secondary, this.solidFooter = false, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final footer = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (primary != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 4), child: primary),
        if (secondary != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: secondary),
        const SizedBox(height: 12),
      ],
    );
    return Scaffold(
      backgroundColor: t.background,
      appBar: embedded ? null : AppBar(
        backgroundColor: t.background,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: Navigator.of(context).canPop()
            ? IconButton(tooltip: tr('뒤로'), icon: const Icon(Icons.chevron_left, size: 30), onPressed: () => Navigator.pop(context))
            : null,
      ),
      body: SafeArea(
        top: false,
        bottom: !solidFooter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 24, height: 32 / 24, fontWeight: FontWeight.w600, letterSpacing: -0.5, color: t.textPrimary),
                  ),
                  const SizedBox(height: 28),
                  ...body,
                ],
              ),
            ),
            if (solidFooter)
              Container(
                color: t.background,
                padding: EdgeInsets.only(top: 10, bottom: MediaQuery.paddingOf(context).bottom),
                child: footer,
              )
            else
              footer,
          ],
        ),
      ),
    );
  }
}

Widget _textAction(BuildContext context, String label, VoidCallback onPressed) {
  final t = context.theme;
  return SizedBox(
    height: 44,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(foregroundColor: t.textSecondary, textStyle: const TextStyle(fontSize: 15)),
      child: Text(label),
    ),
  );
}

class OnboardingKeyGuide extends StatelessWidget {
  final VoidCallback onHaveKey;

  /// After AI Studio opened; [onHaveKey] when not given.
  final VoidCallback? onOpened;

  /// Inside the key flow, which has its own header.
  final bool embedded;
  const OnboardingKeyGuide({super.key, required this.onHaveKey, this.onOpened, this.embedded = false});

  static final studio = Uri.parse('https://aistudio.google.com/app/apikey');

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget step(int n, String title, String sub) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: t.surface, shape: BoxShape.circle),
            child: Text('$n', style: TextStyle(fontSize: 11, color: t.textSecondary)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: t.textPrimary),
                ),
                const SizedBox(height: 4),
                Text(sub, style: TextStyle(fontSize: 12, color: t.textTertiary)),
              ],
            ),
          ),
        ],
      ),
    );
    return _Step(
      title: tr('API 키를\n복사해 주세요'),
      solidFooter: true,
      embedded: embedded,
      body: [
        // 키 발급 과정 애니메이션. SUIT는 이 그래픽에만 적용해요.
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: ApiKeyGuideGraphic(background: t.background, fontFamily: 'SUIT'),
        ),
        const SizedBox(height: 20),
        step(1, tr('Google AI Studio에 로그인해요'), tr('이미 있는 Google 계정으로 사용할 수 있어요')),
        step(2, tr('목록에서 API 키를 복사해요'), tr("키가 없다면 'API 키 만들기'를 눌러요")),
        step(3, tr('키를 복사해서 돌아와요'), tr('다음 화면에서 붙여넣기만 하면 끝나요')),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(10)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('무료로 쓸 수 있나요?'),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: t.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(tr('결제 정보를 등록하지 않으면 요금이 나가지 않아요.\n하루 사용량은 Google 정책에 따라 달라질 수 있어요.'), style: TextStyle(fontSize: 12, height: 1.5, color: t.textSecondary)),
            ],
          ),
        ),
        // 스크롤 끝에서 박스가 하단 버튼에 붙지 않도록 64px 여백.
        const SizedBox(height: 64),
      ],
      primary: PrimaryButton(tr('Google AI Studio 열기'), icon: Icons.north_east, onPressed: () => _openStudio(context)),
      secondary: _textAction(context, tr('이미 키가 있어요'), onHaveKey),
    );
  }

  /// Google blocks its sign-in inside embedded web views, so AI Studio opens in the browser. On
  /// return the user goes on to paste the key.
  Future<void> _openStudio(BuildContext context) async {
    try {
      await Links.open(studio);
    } catch (_) {
      if (context.mounted) showMessage(context, tr('브라우저를 열지 못했어요.'));
      return;
    }
    if (context.mounted) (onOpened ?? onHaveKey)();
  }
}
