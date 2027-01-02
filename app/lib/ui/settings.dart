import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'music_service_picker.dart';
import 'quiz.dart' show openReview;
import 'song_actions.dart';
import '../app/account.dart';
import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/platform_services.dart';
import '../app/quiz_sounds.dart';
import '../app/theme.dart';
import '../app/vinylo_links.dart';
import '../core/collection.dart';
import '../core/llm.dart';
import '../core/models.dart';
import '../core/music_service.dart';
import '../core/playback.dart';
import 'calendar.dart';
import 'coin_sheet.dart';
import 'components.dart';
import 'engine_settings.dart';
import 'gallery.dart';
import 'gallery/gallery_styles.dart';
import 'my/my_page_widgets.dart';
import 'onboarding.dart';
import 'onboarding/key_flow.dart';
import 'share_card.dart';
import 'share_image.dart';

/// The "My page" tab: who the user is and what they collected. Everything to set is behind the gear.
class MyPageView extends StatelessWidget {
  const MyPageView({super.key});

  static void _openSettings(BuildContext context, {String? group}) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SettingsView(openGroup: group)));

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    if (model.settingsAsked) {
      model.settingsAsked = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) _openSettings(context, group: 'engine');
      });
    }
    final conquered = galleryEntries(model);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('마이페이지')),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(tooltip: tr('설정'), icon: const Icon(Icons.settings_outlined), onPressed: () => _openSettings(context)),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (model.account case final a?)
            ProfileHeader(account: a, onTap: () => _openSettings(context, group: 'account'))
          else if (model.googleAvailable || model.appleAvailable)
            SignInCard(
              songs: model.collection.songs.length,
              server: model.accountApi.isConfigured,
              onApple: model.appleAvailable ? () => signInWith(context, apple: true) : null,
              onGoogle: model.googleAvailable ? () => signInWith(context, apple: false) : null,
            ),
          const SizedBox(height: 12),
          MyStatTiles(
            songs: model.collection.songs.length,
            conquered: conquered.length,
            phrases: model.collection.phrases.length,
            words: model.collection.words.where((w) => w.kind != WordKind.grammar).length,
            onSongs: () => model.selectTab(AppTab.library),
            onConquered: () => model.selectTab(AppTab.gallery),
            onPhrases: () => model.openPhrases(words: false),
            onWords: () => model.openPhrases(words: true),
          ),
          // Conquered songs not looked at for two weeks, the oldest first.
          if (conquered.where((e) => e.faded && model.canQuiz(e.songID)).toList() case final dusty when dusty.isNotEmpty) ...[
            const SizedBox(height: 8),
            ReviewTile(count: dusty.length, onTap: () => openReview(context, dusty.reduce((a, b) => a.restedDays >= b.restedDays ? a : b).songID)),
          ],
          const SizedBox(height: 20),
          Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: SectionLabel(tr('내 컬렉션 달력'))),
          const CollectionCalendar(),
          const SizedBox(height: 20),
          SecondaryButton(tr('쿠폰 입력'), icon: Icons.confirmation_number_outlined, onPressed: () => showCouponDialog(context)),
          const SizedBox(height: 16),
          const _TrialGroup(),
        ],
      ),
    );
  }
}

/// One of Vinylo's web pages, over the app.
Future<void> openPage(BuildContext context, Uri url) async {
  try {
    await Links.openInApp(url);
  } catch (_) {
    if (context.mounted) showMessage(context, tr('브라우저를 열지 못했어요.'));
  }
}

Future<void> signInWith(BuildContext context, {required bool apple}) async {
  final model = context.readModel;
  String? failure;
  try {
    await (apple ? model.signInApple() : model.signInGoogle());
  } on GoogleSignInException catch (e) {
    failure = tr('Google 로그인에 실패했어요: {0}', [e.description ?? e.code.name]);
  } on SignInWithAppleException catch (e) {
    failure = tr('Apple 로그인에 실패했어요: {0}', ['$e']);
  } on AccountApiException catch (e) {
    failure = tr('로그인하지 못했어요: {0}', ['$e']);
  }
  if (failure != null && context.mounted) showMessage(context, failure);
}

/// 정복 증서 of a conquered song, to keep or share, with the name on it.
Future<void> showCertificate(BuildContext context, GalleryEntry entry) {
  String? holder(AppModel m) => m.settings.certificateName ?? (m.account == null ? null : accountName(m.account!));
  return showStoryShare(
    context,
    Builder(builder: (context) => CertificatePoster(entry, holder: holder(context.model))),
    extra: Builder(builder: (context) {
      final model = context.model;
      final name = holder(model);
      return TextButton.icon(
        icon: const Icon(Icons.edit_outlined, size: 18),
        label: Text((name ?? '').isEmpty ? tr('내 이름 넣기') : tr('이름 바꾸기')),
        style: TextButton.styleFrom(foregroundColor: context.theme.textPrimary),
        onPressed: () async {
          final v = await showDialog<String>(context: context, builder: (_) => _NameDialog(name ?? ''));
          if (v != null) model.updateSettings((s) => s.certificateName = v);
        },
      );
    }),
  );
}

class _NameDialog extends StatefulWidget {
  final String name;
  const _NameDialog(this.name);
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _field = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return AlertDialog(
      title: Text(tr('증서에 넣을 이름'), style: TextStyle(color: t.textPrimary, fontSize: 18)),
      content: TextField(
        controller: _field,
        autofocus: true,
        maxLength: 20,
        style: TextStyle(color: t.textPrimary),
        decoration: InputDecoration(helperText: tr('비워 두면 이름 없이 만들어요'), helperStyle: TextStyle(color: t.textTertiary)),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('취소'), style: TextStyle(color: t.textSecondary))),
        TextButton(
          onPressed: () => Navigator.pop(context, _field.text.trim()),
          child: Text(tr('저장'), style: TextStyle(color: t.textPrimary, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

/// 실험중: looks on trial, to be chosen between on the phone.
class _TrialGroup extends StatefulWidget {
  const _TrialGroup();

  @override
  State<_TrialGroup> createState() => _TrialGroupState();
}

class _TrialGroupState extends State<_TrialGroup> {
  bool _open = false;

  void _toggle() {
    setState(() => _open = !_open);
    if (!_open) return;
    // It is the last thing on the page: bring what opens into view.
    Future.delayed(const Duration(milliseconds: 240), () {
      if (mounted) Scrollable.ensureVisible(context, alignment: 1, duration: const Duration(milliseconds: 220), alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    });
  }

  /// A setting with a few choices, side by side.
  Widget _choice<T>(String title, T value, Map<T, String> options, ValueChanged<T> onChanged) {
    final t = context.theme;
    return ListTile(
      title: Text(title, style: TextStyle(fontSize: 15, color: t.textPrimary)),
      trailing: SegmentedButton<T>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: t.accent,
          selectedForegroundColor: t.onAccent,
          foregroundColor: t.textSecondary,
          side: BorderSide(color: t.stroke),
          visualDensity: VisualDensity.compact,
        ),
        segments: [for (final o in options.entries) ButtonSegment(value: o.key, label: Text(o.value, style: const TextStyle(fontSize: 13)))],
        selected: {value},
        onSelectionChanged: (v) => onChanged(v.first),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final s = model.settings;
    return _GroupBox(
      title: tr('실험중'),
      summary: tr('퀴즈'),
      open: _open,
      onTap: _toggle,
      children: [
        // 지금 풀 곡 2 across, the record and the stages around it are settled (2026-12-23).
        _choice(tr('유형별 보기'), s.quizByKind, const {false: 'Off', true: 'On'}, (v) => model.updateSettings((x) => x.quizByKind = v)),
        _choice(tr('에너지 모양'), s.energyRing, {true: tr('링'), false: tr('배터리')}, (v) => model.updateSettings((x) => x.energyRing = v)),
        _choice(tr('퀴즈 미니 플레이어'), s.quizMiniPlayer, const {false: 'Off', true: 'On'}, (v) => model.updateSettings((x) => x.quizMiniPlayer = v)),
        _choice(tr('쓰기 문제'), s.quizWriteChips, {false: tr('키보드'), true: tr('칩')}, (v) => model.updateSettings((x) => x.quizWriteChips = v)),
        _choice(tr('단어 쓰기 칸'), s.quizWriteBoxes, const {false: 'A1', true: 'A3'}, (v) => model.updateSettings((x) => x.quizWriteBoxes = v)),
        _choice(tr('말해서 채우기'), s.quizSayButton, const {false: 'Off', true: 'On'}, (v) => model.updateSettings((x) => x.quizSayButton = v)),
        // The quiz's sounds are set here only, not on its top bar (12/31).
        _choice(tr('퀴즈 효과음'), model.prefs.getBool(QuizSounds.prefKey) ?? true, const {false: 'Off', true: 'On'}, (v) {
          model.prefs.setBool(QuizSounds.prefKey, v);
          setState(() {});
        }),
      ],
    );
  }
}

/// A closed row with a group's title and its current setting; tapped, its settings open under it.
class _GroupBox extends StatelessWidget {
  final String title, summary;
  final bool open;
  final VoidCallback onTap;
  final List<Widget> children;
  const _GroupBox({required this.title, required this.summary, required this.open, required this.onTap, required this.children});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(children: [
            ListTile(
              title: Text(title, style: TextStyle(color: t.textPrimary, fontWeight: FontWeight.w600)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: t.textTertiary, fontSize: 13)),
                ),
                const SizedBox(width: 4),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 220),
                  child: Icon(Icons.expand_more_rounded, color: t.textTertiary),
                ),
              ]),
              onTap: onTap,
            ),
            if (open) ...[Divider(height: 1, thickness: 1, color: t.stroke.withValues(alpha: 0.6)), ...children],
          ]),
        ),
      ),
    );
  }
}

/// FG-09 Settings (RQ-14, RQ-15, RQ-18, PR-10), opened from My page.
class SettingsView extends StatefulWidget {
  /// The group that starts open, if any.
  final String? openGroup;
  const SettingsView({super.key, this.openGroup});
  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  bool _advanced = false;

  /// The one group that is open (one at a time).
  late String? _open = widget.openGroup;

  /// Spotify's login is left out of builds for now (no client ID); its row stays hidden.
  static const _spotifyRow = false;

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final t = context.theme;
    final s = model.settings;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('설정')),
      ),
      body: ListView(
        padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (model.collection.songs.isNotEmpty)
            _section(null, [
              _nav(tr('내 컬렉션 자랑하기'), () => showShareCard(context)),
            ]),
          const SizedBox(height: 8),
          _group('theme', tr('테마'), '${tr(s.themeBase.label)} · ${tr(s.accent.label)}', [
            ListTile(
              title: Text(tr('배경'), style: TextStyle(color: t.textPrimary)),
              trailing: SegmentedButton<ThemeBase>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: t.accent,
                  selectedForegroundColor: t.onAccent,
                  foregroundColor: t.textSecondary,
                  side: BorderSide(color: t.stroke),
                  visualDensity: VisualDensity.compact,
                ),
                segments: [
                  for (final b in ThemeBase.values)
                    ButtonSegment(
                      value: b,
                      label: Text(
                        tr(b.label),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                ],
                selected: {s.themeBase},
                onSelectionChanged: (v) =>
                    model.updateSettings((x) => x.themeBase = v.first),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('포인트 색'),
                    style: TextStyle(fontSize: 16, color: t.textPrimary),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (final a in AccentColor.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 14),
                          child: Semantics(
                            button: true,
                            selected: s.accent == a,
                            label: tr('포인트 색 {0}', [a.label]),
                            excludeSemantics: true,
                            child: GestureDetector(
                              onTap: () =>
                                  model.updateSettings((x) => x.accent = a),
                              child: Column(
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: a.color,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: s.accent == a
                                            ? t.textPrimary
                                            : Colors.transparent,
                                        width: 2.5,
                                      ),
                                    ),
                                    child: s.accent == a
                                        ? const Icon(
                                            Icons.check,
                                            size: 18,
                                            color: Color(0xFF16171B),
                                          )
                                        : null,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    tr(a.label),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: t.textTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            SwitchListTile(
              title: Text(tr('정복한 곡 금색 테두리'), style: TextStyle(color: t.textPrimary)),
              subtitle: Text(tr('홈 컬렉션의 커버와 LP에 둘러요'), style: TextStyle(fontSize: 12, color: t.textTertiary)),
              value: s.homeGoldRim,
              onChanged: (v) => model.updateSettings((x) => x.homeGoldRim = v),
            ),
          ]),
          _group('engine', tr('번역 엔진'), !model.currentEngine().isAvailable ? tr('선택 안 함') : switch (s.engine) {
            EngineKind.onDevice => tr('온디바이스'),
            EngineKind.gateway => tr('LLM 게이트웨이'),
            _ => 'Gemini API',
          }, [
            ..._engines(model),
            const SizedBox(height: 10),
          ]),
          _group('language', tr('언어'), '${Language.named(s.uiLanguage).nativeName} · ${s.studiesKorean ? tr('한국어') : tr('영어')}', [
            ListTile(
              leading: Icon(Icons.language, color: t.textSecondary),
              // The English word stays visible so a user can always find the way back.
              title: Text(
                I18n.lang == 'en'
                    ? 'App language'
                    : '${tr('앱 언어')} · App language',
                style: TextStyle(color: t.textPrimary),
              ),
              subtitle: Text(
                tr('새로 추가하는 노래도 이 언어로 번역해요. 다른 언어는 노래마다 고를 수 있어요'),
                style: TextStyle(fontSize: 12, color: t.textTertiary),
              ),
              trailing: _languageMenu(s.uiLanguage, Language.uiLanguages, model.setLanguage),
            ),
            // 배울 언어 (2026-12-27): the songs recommended are in it. English or Korean for now.
            ListTile(
              leading: Icon(Icons.music_note_rounded, color: t.textSecondary),
              title: Text(tr('배울 언어'), style: TextStyle(color: t.textPrimary)),
              subtitle: Text(tr('이 언어로 된 노래를 추천해요'), style: TextStyle(fontSize: 12, color: t.textTertiary)),
              trailing: _languageMenu(s.studiesKorean ? 'ko' : 'en', const [Language.english, Language.korean],
                  (v) => model.updateSettings((x) => x.studiesKorean = v == 'ko')),
            ),
          ]),
          _group('lyrics', tr('가사 기본 설정'), s.showReading ? tr('발음 켬') : tr('발음 끔'), [
            // 해석 is always shown; 발음 is toggled per song in the player, this is its default.
            SwitchListTile(
              title: Text(tr('발음 표시'), style: TextStyle(color: t.textPrimary)),
              value: s.showReading,
              onChanged: (v) => model.updateSettings((x) => x.showReading = v),
            ),
          ]),
          _group('reminder', tr('학습 알림'), s.reminderAt == null ? tr('끔') : clockText(s.reminderAt!), [
            SwitchListTile(
              title: Text(tr('하루 한 번 알려주기'), style: TextStyle(color: t.textPrimary)),
              subtitle: Text(tr('그날 공부했으면 안 보내요'), style: TextStyle(fontSize: 12, color: t.textTertiary)),
              value: s.reminderAt != null,
              onChanged: (v) async {
                if (!await model.setReminder(v ? 21 * 60 : null) && context.mounted) showMessage(context, tr('휴대폰 설정에서 Vinylo 알림을 켜 주세요.'));
              },
            ),
            if (s.reminderAt case final at?)
              ListTile(
                title: Text(tr('알림 시간'), style: TextStyle(color: t.textPrimary)),
                trailing: Text(clockText(at), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.brandInk)),
                onTap: () async {
                  final m = await pickReminderTime(context, at);
                  if (m != null) await model.setReminder(m);
                },
              ),
          ]),
          // The music app the user listens with (songs started from the home go there), and whether
          // Vinylo can follow it: notification access on Android, Apple Music (MusicKit) on iOS. iOS
          // can follow no other app yet.
          _group('music', tr('음악 앱'), _musicSummary(model), [
            ListTile(
              leading: model.musicService == null ? Icon(Icons.music_note_outlined, color: t.textSecondary) : MusicServiceIcon(model.musicService!, size: 28),
              title: Text(model.musicService == null ? tr('선택 안 함') : tr(model.musicService!.label), style: TextStyle(color: t.textPrimary)),
              subtitle: model.musicService == null
                  ? Text(isIOS ? tr('고르면 앨범을 누를 때 그 앱으로 바로 갈 수 있어요') : tr('지금은 마지막으로 쓴 음악 앱에서 틀어요'),
                      style: TextStyle(fontSize: 12, color: t.textTertiary))
                  : null,
              trailing: Icon(Icons.chevron_right_rounded, color: t.textTertiary),
              onTap: () => showMusicServicePicker(context),
            ),
            if (MusicApp.supported && (!isIOS || model.musicService == null || model.musicService == MusicService.appleMusic))
              ListTile(
                leading: Icon(
                  model.musicAppAccess
                      ? Icons.check_circle_rounded
                      : Icons.music_note_outlined,
                  color: model.musicAppAccess ? t.brand : t.textSecondary,
                ),
                title: Text(
                  isIOS ? tr('Apple Music 연결') : tr('음악 앱 연결'),
                  style: TextStyle(color: t.textPrimary),
                ),
                subtitle: Text(
                  model.musicAppAccess
                      ? (model.activeSourceID == SourceID.musicApp &&
                                model.nowPlaying?.appName != null
                            ? tr('연결됨 · 지금 {0}', [model.nowPlaying!.appName!])
                            : tr('연결됨'))
                      : isIOS
                      ? tr('연결하면 Apple Music으로 듣는 곡의 가사가 따라오고, Vinylo에서 재생을 제어할 수 있어요')
                      : tr('연결 안 됨'),
                  style: TextStyle(fontSize: 12, color: t.textTertiary),
                ),
                trailing: model.musicAppAccess
                    ? null
                    : TextButton(
                        onPressed: () => _connectMusicApp(model),
                        child: Text(
                          tr('연결하기'),
                          style: TextStyle(
                            color: t.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
              ),
            if (isIOS && model.musicService != null && model.musicService != MusicService.appleMusic)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Text(
                  tr('iOS에서는 아직 Apple Music만 듣는 곡의 가사가 자동으로 따라와요. 다른 음악 앱은 노래를 튼 뒤 돌아와서, 듣고 있는 줄을 탭해 가사를 맞춰 주세요. Vinylo가 더 성장하면 다른 음악 앱과도 연결할게요!'),
                  style: TextStyle(fontSize: 12, height: 1.5, color: t.textTertiary),
                ),
              ),
          ]),
          _group('account', tr('계정 및 데이터'), model.account?.email ?? model.account?.name ?? tr('로그인 안 됨'), [
            if (model.googleAvailable || model.appleAvailable || model.account != null) ...[
              if (model.account case final a?) ...[
                ListTile(
                  leading: Icon(
                    a.isApple ? Icons.apple : Icons.account_circle_outlined,
                    color: t.textPrimary,
                    size: 28,
                  ),
                  title: Text(
                    a.isApple ? tr('Apple 계정') : tr('Google 계정'),
                    style: TextStyle(color: t.textPrimary),
                  ),
                  subtitle: Text(
                    a.email ?? a.name ?? tr('이메일 비공개'),
                    style: TextStyle(fontSize: 12, color: t.textTertiary),
                  ),
                  trailing: TextButton(
                    onPressed: () => _signOut(model),
                    child: Text(
                      tr('로그아웃'),
                      style: TextStyle(color: t.textSecondary),
                    ),
                  ),
                ),
                ListTile(
                  title: Text(
                    tr('계정 삭제'),
                    style: const TextStyle(color: Color(0xFFE5484D)),
                  ),
                  onTap: () => _deleteAccount(model),
                ),
                ListTile(
                  title: Text(tr('웹에서 계정 삭제 요청'), style: TextStyle(color: t.textPrimary)),
                  trailing: Icon(Icons.open_in_new_rounded, size: 18, color: t.textTertiary),
                  onTap: () => openPage(context, VinyloLinks.accountDeletion),
                ),
              ] else ...[
                if (model.appleAvailable)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: SignInWithAppleButton(
                      text: tr('Apple로 로그인'),
                      height: 44,
                      style: t.isDark
                          ? SignInWithAppleButtonStyle.white
                          : SignInWithAppleButtonStyle.black,
                      onPressed: () => signInWith(context, apple: true),
                    ),
                  ),
                if (model.googleAvailable)
                  ListTile(
                    leading: Icon(
                      Icons.account_circle_outlined,
                      color: t.textPrimary,
                      size: 28,
                    ),
                    title: Text(
                      tr('Google 계정'),
                      style: TextStyle(color: t.textPrimary),
                    ),
                    trailing: TextButton(
                      onPressed: () => signInWith(context, apple: false),
                      child: Text(
                        tr('로그인'),
                        style: TextStyle(
                          color: t.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    model.accountApi.isConfigured
                        ? tr('선택 사항 · 계정 정보(이메일, 이름)만 저장하고 가사는 저장하지 않아요')
                        : tr('선택 사항 · 계정 정보만 이 기기에 저장해요'),
                    style: TextStyle(fontSize: 12, color: t.textTertiary),
                  ),
                ),
              ],
            ],
            _row(
              tr('저장 공간 사용량'),
              trailing: StorageMeter.format(model.storageUsedBytes),
            ),
            _nav(tr('컬렉션 내보내기'), _export),
            _nav(tr('컬렉션 가져오기'), _import),
            if (ModelManager.isInstalled)
              _destructive(tr('온디바이스 모델 삭제'), () {
                ModelManager.deleteModel();
                setState(() {});
              }),
            _destructive(tr('전체 삭제'), _deleteAll),
          ]),
          if (_spotifyRow && SpotifyAuth.available)
            _section('Spotify', [
              ListTile(
                leading: Image.asset(
                  'assets/brand/spotify_icon_green.png',
                  width: 28,
                  height: 28,
                ),
                title: Text(
                  tr('Spotify 계정'),
                  style: TextStyle(color: t.textPrimary),
                ),
                subtitle: Text(
                  model.spotifyConnected ? tr('로그인됨') : tr('연결 안 됨'),
                  style: TextStyle(fontSize: 12, color: t.textTertiary),
                ),
                trailing: model.spotifyConnected
                    ? TextButton(
                        onPressed: () => _logout(model),
                        child: Text(
                          tr('로그아웃'),
                          style: TextStyle(color: t.textSecondary),
                        ),
                      )
                    : model.spotifyAuth.isConfigured
                    ? TextButton(
                        onPressed: () => model.connect(SourceID.spotify),
                        child: Text(
                          tr('연결하기'),
                          style: TextStyle(
                            color: t.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    : null,
              ),
              if (model.spotifyConnected) ...[
                ListTile(
                  leading: Icon(
                    model.usingSpotifyApp
                        ? Icons.check_circle_rounded
                        : Icons.info_outline_rounded,
                    color: model.usingSpotifyApp ? t.brand : t.textTertiary,
                  ),
                  title: Text(tr('재생'), style: TextStyle(color: t.textPrimary)),
                  subtitle: Text(
                    model.usingSpotifyApp
                        ? tr('Spotify 앱으로 재생 · 앱 전환 없이 백그라운드에서 재생해요')
                        : (model.spotifyRemoteIssue ??
                              tr('Spotify 앱에 연결하는 중…')),
                    style: TextStyle(fontSize: 12, color: t.textTertiary),
                  ),
                  trailing: model.usingSpotifyApp
                      ? null
                      : TextButton(
                          onPressed: () =>
                              model.attachSpotify(retryRemote: true),
                          child: Text(
                            tr('다시 연결'),
                            style: TextStyle(
                              color: t.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    tr(
                      '노래는 휴대폰의 Spotify 앱으로 재생돼요 (Spotify Premium 필요). 지금 듣는 곡의 가사가 자동으로 따라와요.',
                    ),
                    style: TextStyle(fontSize: 12, color: t.textTertiary),
                  ),
                ),
              ],
            ]),
          _section(null, [
            _nav(tr('피드백 보내기'), () => showFeedback(context)),
          ]),
          // Vinylo's public pages (QA #131) and the licenses. The dictionaries ask to be credited; the
          // voice model's terms have to come with the app, and that the voice is AI.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: InfoSection([
              for (final (icon, label, url) in [
                (Icons.support_agent_rounded, tr('고객지원'), VinyloLinks.support),
                (Icons.description_outlined, tr('이용약관'), VinyloLinks.terms),
                (Icons.privacy_tip_outlined, tr('개인정보처리방침'), VinyloLinks.privacy),
                (Icons.copyright_rounded, tr('저작권 문의'), VinyloLinks.copyright),
                (Icons.person_remove_outlined, tr('계정 삭제 안내'), VinyloLinks.accountDeletion),
              ])
                InfoRow(icon, label, () => openPage(context, url), web: true),
              InfoRow(Icons.code_rounded, tr('오픈소스 라이선스'),
                  () => showLicensePage(context: context, applicationName: 'Vinylo', applicationVersion: appVersion)),
            ]),
          ),
          _section(null, [
            ListTile(
              title: Text(tr('버전'), style: TextStyle(color: t.textPrimary)),
              trailing: Text(
                '$appVersion (${Platform.isIOS ? 'iOS' : 'Android'})',
                style: TextStyle(color: t.textSecondary, fontSize: 14),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Text(
                tr(
                  '가사는 앱 안의 브라우저에서 찾아 가져오거나 붙여넣어요. 가사와 번역은 이 기기에만 저장되고, 가사는 선택한 번역 엔진으로만 전송돼요. 로그인하면 노래 제목·아티스트와 학습 기록만 서버에 저장돼요.',
                ),
                style: TextStyle(fontSize: 12, color: t.textTertiary),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  /// A dropdown of languages by their own names. A saved value that is no longer offered stays listed.
  Widget _languageMenu(
    String value,
    List<Language> options,
    ValueChanged<String> onChanged,
  ) {
    final t = context.theme;
    final items = [
      ...options,
      if (!options.any((l) => l.code == value)) Language.named(value),
    ];
    return DropdownButton<String>(
      value: value,
      underline: const SizedBox(),
      dropdownColor: t.surfaceRaised,
      style: TextStyle(color: t.textSecondary, fontSize: 15),
      items: [
        for (final l in items)
          DropdownMenuItem(value: l.code, child: Text(l.nativeName)),
      ],
      onChanged: (v) => v == null ? null : onChanged(v),
    );
  }

  /// A closed row with the group's title and its current setting; tapped, its settings open under
  /// it and any other group closes.
  Widget _group(String id, String title, String summary, List<Widget> children) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: _GroupBox(
          title: title,
          summary: summary,
          open: _open == id,
          onTap: () => setState(() => _open = _open == id ? null : id),
          children: children,
        ),
      );

  String _musicSummary(AppModel model) {
    final s = model.musicService;
    final name = s == null ? tr('선택 안 함') : tr(s.label);
    final linked = model.musicAppAccess && (!isIOS || s == null || s == MusicService.appleMusic);
    if (s == null) return linked ? tr('재생 중인 앱에 연결됨') : name;
    return linked ? '$name · ${tr('연결됨')}' : name;
  }

  Widget _section(String? title, List<Widget> children) {
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SectionLabel(title),
            ),
          Container(
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: Column(children: children),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, {required String trailing}) {
    final t = context.theme;
    return ListTile(
      title: Text(label, style: TextStyle(color: t.textPrimary)),
      trailing: Text(
        trailing,
        style: TextStyle(color: t.textSecondary, fontSize: 14),
      ),
    );
  }

  Widget _nav(String label, VoidCallback onTap) {
    final t = context.theme;
    return ListTile(
      title: Text(label, style: TextStyle(color: t.textPrimary)),
      trailing: Icon(Icons.chevron_right, color: t.textTertiary),
      onTap: onTap,
    );
  }

  Widget _destructive(String label, VoidCallback onTap) => ListTile(
    title: Text(label, style: const TextStyle(color: Color(0xFFE57373))),
    onTap: onTap,
  );

  /// QA #40: each engine with how it stands. One that isn't ready is got ready first; the engine in
  /// use stays until then.
  List<Widget> _engines(AppModel model) {
    final s = model.settings;
    void open(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
    void use(EngineKind kind) {
      if (s.engine == kind) return;
      Haptics.light();
      model.updateSettings((x) => x.engine = kind);
    }

    final installed = ModelManager.isInstalled;
    final size = StorageMeter.format(ModelManager.approximateBytes);
    final key = model.apiKey(EngineKind.gemini) ?? '';
    final gateway = (model.apiKey(EngineKind.gateway) ?? '').isNotEmpty && s.gatewayURL.isNotEmpty && s.gatewayModel.isNotEmpty;
    final t = context.theme;
    return [
      EngineTile(
        icon: Icons.phone_android_rounded,
        title: tr('온디바이스'),
        subtitle: tr('무료예요. 가사를 밖으로 보내지 않고 폰 안에서 번역해요. 클라우드보다 느리고 덜 정확할 수 있어요.'),
        chosen: s.engine == EngineKind.onDevice,
        ready: ModelManager.isSupported && installed,
        status: !ModelManager.isSupported
            ? tr('이 기기에서는 지원하지 않아요')
            : installed
                ? tr('번역 모델 설치됨')
                : tr('모델을 받으면 바로 바뀌어요 · {0} · Wi-Fi 권장', [size]),
        action: ModelManager.isSupported && !installed ? tr('모델 받기') : null,
        progress: model.modelProgress,
        onTap: () {
          if (!ModelManager.isSupported || model.modelProgress != null) return;
          installed ? use(EngineKind.onDevice) : _getModel(model);
        },
        onAction: () => _getModel(model),
        onCancel: ModelManager.cancelDownload,
      ),
      EngineTile(
        icon: Icons.auto_awesome_rounded,
        title: 'Gemini API',
        subtitle: tr('내 Google AI 키로 번역해요. 가사는 Google로 전송돼요.'),
        chosen: s.engine == EngineKind.gemini,
        ready: key.isNotEmpty,
        status: key.isEmpty ? tr('키 없음 · 눌러서 연결') : tr('키 연결됨 · {0}', ['••••${key.length > 8 ? key.substring(key.length - 4) : ''}']),
        onTap: () => key.isEmpty ? showKeyFlow(context) : use(EngineKind.gemini),
        onDetail: key.isEmpty ? null : () => open(const APIKeyEntryView()),
      ),
      // Words only a few know: folded away, unless it is the one chosen.
      if (_advanced || s.engine == EngineKind.gateway)
        EngineTile(
          icon: Icons.hub_outlined,
          title: tr('LLM 게이트웨이'),
          subtitle: tr('OpenAI 호환 서버를 직접 연결해요.'),
          chosen: s.engine == EngineKind.gateway,
          ready: gateway,
          status: gateway ? s.gatewayModel : tr('설정 필요'),
          onTap: () => gateway ? use(EngineKind.gateway) : open(const EndpointSettingsView(kind: EngineKind.gateway)),
          onDetail: () => open(const EndpointSettingsView(kind: EngineKind.gateway)),
        )
      else
        ListTile(
          title: Text(tr('고급'), style: TextStyle(fontSize: 14, color: t.textSecondary)),
          trailing: Icon(Icons.expand_more_rounded, color: t.textTertiary),
          onTap: () => setState(() => _advanced = true),
        ),
    ];
  }

  Future<void> _getModel(AppModel model) async {
    if (model.modelProgress != null) return;
    final ok = await confirmDialog(
      context,
      title: tr('번역 모델을 받을까요?'),
      message: tr('{0}를 내려받아요. 모바일 데이터를 쓸 수 있으니 Wi-Fi에서 받는 걸 권장해요. 중간에 멈춰도 이어서 받아요.',
          [StorageMeter.format(ModelManager.approximateBytes)]),
      confirm: tr('받기'),
    );
    if (!ok) return;
    String message;
    try {
      await model.downloadModel();
      message = tr('번역 모델을 설치했어요.');
    } on CancelledException {
      message = tr('다운로드를 멈췄어요. 다시 누르면 이어서 받아요.');
    } catch (_) {
      message = tr('모델을 내려받지 못했어요. 다시 시도하면 이어서 받아요.');
    }
    if (mounted) showMessage(context, message);
  }

  Future<void> _signOut(AppModel model) async {
    final ok = await confirmDialog(
      context,
      title: tr('계정에서 로그아웃할까요?'),
      message: tr('이 기기에서 계정 정보를 지워요. 계정은 그대로 남아 있어요.'),
      confirm: tr('로그아웃'),
      destructive: true,
    );
    if (ok) await model.signOut();
  }

  /// Account deletion (App Store guideline 5.1.1(v)): asks once, then re-authenticates.
  Future<void> _deleteAccount(AppModel model) async {
    final ok = await confirmDialog(
      context,
      title: tr('계정을 삭제할까요?'),
      message: tr(
        '본인 확인을 위해 한 번 더 로그인해요. 서버의 계정 정보가 지워지고 로그아웃돼요. 이 기기의 노래와 가사는 그대로예요.',
      ),
      confirm: tr('삭제'),
      destructive: true,
    );
    if (!ok) return;
    try {
      if (await model.deleteAccount() && mounted) {
        showMessage(context, tr('계정을 삭제했어요.'));
      }
    } catch (e) {
      if (mounted) showMessage(context, tr('계정을 삭제하지 못했어요: {0}', ['$e']));
    }
  }

  Future<void> _logout(AppModel model) async {
    final ok = await confirmDialog(
      context,
      title: tr('Spotify에서 로그아웃할까요?'),
      message: tr('내 플레이리스트를 더 불러올 수 없어요. 다른 음악 앱으로 듣는 곡의 가사는 계속 따라와요.'),
      confirm: tr('로그아웃'),
      destructive: true,
    );
    if (ok) await model.disconnect(SourceID.spotify);
  }

  Future<void> _connectMusicApp(AppModel model) async {
    if (await confirmMusicAppAccess(context)) {
      await model.requestMusicAppAccess();
    }
  }

  Future<void> _export() async {
    final model = context.readModel;
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/Vinylo-collection.json');
      await f.writeAsString(model.exportData(), flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(f.path, mimeType: 'application/json')],
          subject: tr('Vinylo 컬렉션'),
        ),
      );
    } catch (_) {
      if (mounted) showMessage(context, tr('내보내지 못했어요.'));
    }
  }

  Future<void> _import() async {
    final model = context.readModel;
    String message;
    try {
      final files = await FilePicker.pickFiles(type: FileType.any);
      final path = files.isEmpty ? null : files.single.path;
      if (path == null) return;
      final report = model.importData(
        utf8.decode(await File(path).readAsBytes()),
      );
      message = tr('노래 {0}곡, 문장 {1}개를 가져왔어요.', [
        report.songsAdded,
        report.phrasesAdded,
      ]);
    } on ImportError catch (e) {
      message = e.newerSchema != null
          ? tr('더 새로운 버전의 앱에서 만든 파일이에요. 앱을 업데이트해 주세요.')
          : tr('파일을 읽을 수 없어요. 아무것도 변경되지 않았어요.');
    } catch (_) {
      message = tr('파일을 읽을 수 없어요. 아무것도 변경되지 않았어요.');
    }
    if (mounted) showMessage(context, message);
  }

  Future<void> _deleteAll() async {
    final ok = await confirmDialog(
      context,
      title: tr('모든 데이터를 삭제할까요?'),
      message: tr('컬렉션, 번역, 저장한 문장, 커버, 모델 파일, API 키가 모두 삭제돼요. 되돌릴 수 없어요.'),
      confirm: tr('전체 삭제'),
      destructive: true,
    );
    if (!ok || !mounted) return;
    final model = context.readModel;
    Navigator.pop(context);
    await model.deleteAll();
  }
}

/// API key entry with "Verify key" (RQ-14, ONRQ-10). Keys are masked after saving and stored
/// only in secure storage.
class APIKeyEntryView extends StatefulWidget {
  final bool showDone;
  const APIKeyEntryView({super.key, this.showDone = false});
  @override
  State<APIKeyEntryView> createState() => _APIKeyEntryViewState();
}

class _APIKeyEntryViewState extends State<APIKeyEntryView> {
  // Gemini is the only engine that takes a personal API key now.
  final EngineKind provider = EngineKind.gemini;
  final _key = TextEditingController();
  String status = 'idle';
  String? failure;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final t = context.theme;
    final saved = model.apiKey(provider);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('API 키')),
        actions: [
          if (widget.showDone)
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                tr('완료'),
                style: TextStyle(
                  color: t.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Gemini API',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: t.textPrimary,
            ),
          ),
          const SizedBox(height: 20),
          if (saved != null && _key.text.isEmpty) ...[
            Row(
              children: [
                Text(tr('저장된 키'), style: TextStyle(color: t.textSecondary)),
                const Spacer(),
                Text(
                  maskSecret(saved),
                  style: TextStyle(
                    color: t.textPrimary,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          OutlinedField(
            controller: _key,
            hint: tr('API 키 입력'),
            obscure: true,
            onChanged: (_) => setState(() {}),
            // Same paste button as onboarding.
            suffix: IconButton(
              tooltip: tr('붙여넣기'),
              icon: Icon(Icons.content_paste, size: 20, color: t.textTertiary),
              onPressed: () async {
                final text =
                    (await Clipboard.getData(Clipboard.kTextPlain))?.text
                        ?.trim() ??
                    '';
                if (mounted && text.isNotEmpty) {
                  setState(() => _key.text = text);
                }
              },
            ),
          ),
          const SizedBox(height: 4),
          // Feedback 11/19 #11: the same help as onboarding, under the field.
          _helpRow(
            Icons.north_east,
            tr('Google AI Studio 열기'),
            tr('API 키 페이지로 바로 가요'),
            () async {
              try {
                await Links.open(OnboardingKeyGuide.studio);
              } catch (_) {
                if (context.mounted) showMessage(context, tr('브라우저를 열지 못했어요.'));
              }
            },
          ),
          _helpRow(
            Icons.menu_book_outlined,
            tr('가져오기 가이드'),
            tr('API 키를 복사하는 3단계'),
            () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (c) =>
                      OnboardingKeyGuide(onHaveKey: () => Navigator.pop(c)),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          const CloudNotice(),
          const SizedBox(height: 12),
          PrimaryButton(
            tr('키 확인'),
            onPressed: _key.text.isEmpty || status == 'verifying'
                ? null
                : _verify,
          ),
          const SizedBox(height: 12),
          if (status == 'verifying')
            const Center(child: CircularProgressIndicator()),
          if (status == 'ok')
            Row(
              children: [
                Icon(Icons.check_circle_outline, color: Colors.green),
                SizedBox(width: 8),
                Text(tr('키가 확인됐어요'), style: TextStyle(color: Colors.green)),
              ],
            ),
          if (status == 'failed')
            Row(
              children: [
                const Icon(Icons.highlight_off, color: Color(0xFFE57373)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    failure ?? '',
                    style: const TextStyle(color: Color(0xFFE57373)),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _helpRow(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap,
  ) {
    final t = context.theme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, size: 20, color: t.textSecondary),
      title: Text(title, style: TextStyle(fontSize: 15, color: t.textPrimary)),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: t.textTertiary),
      ),
      trailing: Icon(Icons.chevron_right, color: t.textTertiary),
      onTap: onTap,
    );
  }

  Future<void> _verify() async {
    final model = context.readModel;
    setState(() => status = 'verifying');
    final key = _key.text.trim();
    try {
      final CloudChatEngine engine = GeminiEngine(key);
      await engine.verifyKey();
      await model.secureStore.set(key, SecretKey.apiKeyFor(provider)!);
      model.updateSettings((s) => s.engine = provider);
      _key.clear();
      if (mounted) setState(() => status = 'ok');
    } on LLMError catch (e) {
      if (mounted) {
        setState(() {
          status = 'failed';
          failure = tr(e.userMessage);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          status = 'failed';
          failure = tr('키를 저장하지 못했어요.');
        });
      }
    }
  }
}
