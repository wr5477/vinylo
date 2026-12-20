import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../app/app_model.dart';
import '../../app/i18n.dart';
import '../../app/platform_services.dart';
import '../../app/theme.dart';
import '../../app/vinylo_links.dart';
import '../../core/llm.dart';
import '../components.dart';
import '../onboarding.dart' show OnboardingKeyGuide;
import 'onboarding_widgets.dart';

/// How the key flow ended; null when the user went back.
enum KeyOutcome { connected, onDevice, saveOnly }

/// Asks for the user's own Gemini key (QA #8, #97): why, three consents, how to get one, paste,
/// check. Opened when the first song is added without an engine that can translate ([adding]), and
/// from the settings while there is no key.
Future<KeyOutcome?> showKeyFlow(BuildContext context, {bool adding = false}) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<KeyOutcome>(settings: const RouteSettings(name: 'gemini_key_flow'), builder: (_) => KeyFlow(adding: adding)));

enum _Step { why, consent, guide, entry, result, under18 }

class KeyFlow extends StatefulWidget {
  final bool adding;
  const KeyFlow({super.key, this.adding = false});

  /// Answers the key check in tests.
  @visibleForTesting
  static http.Client? debugClient;

  @override
  State<KeyFlow> createState() => _KeyFlowState();
}

class _KeyFlowState extends State<KeyFlow> with WidgetsBindingObserver {
  final _steps = [_Step.why];
  final _key = TextEditingController();
  bool _noKey = false, _checking = false;
  bool _age = false, _data = false, _terms = false;
  String? _found;

  /// Something is on the clipboard (iOS, which asks the user before an app may read it).
  bool _paste = false;
  KeyResult _result = KeyResult.ok;
  String? _model;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// Back from the browser, with the key copied there.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _steps.last == _Step.entry && _key.text.isEmpty) _lookForKey();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _key.dispose();
    super.dispose();
  }

  void _go(_Step s) {
    setState(() => _steps.add(s));
    if (s == _Step.entry) _lookForKey();
  }

  void _back() {
    if (_checking) return;
    if (_steps.length == 1) return Navigator.pop(context);
    setState(_steps.removeLast);
  }

  /// Back to [s], or on to it when it was skipped.
  void _return(_Step s) {
    final i = _steps.lastIndexOf(s);
    setState(() => i < 0 ? _steps.last = s : _steps.removeRange(i + 1, _steps.length));
    if (s == _Step.entry) _lookForKey();
  }

  static final _keyShape = RegExp(r'^[0-9A-Za-z_\-.]{30,}$');
  static final _geminiKey = RegExp(r'^(AIza[0-9A-Za-z_\-]{30,}|AQ\.[0-9A-Za-z_\-]{30,})$');

  Future<String> _clipboard() async => (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';

  Future<void> _lookForKey() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final some = await Clipboard.hasStrings();
      if (mounted) setState(() => _paste = some);
      return;
    }
    final text = await _clipboard();
    if (mounted) setState(() => _found = _geminiKey.hasMatch(text) ? text : null);
  }

  Future<void> _pasteKey({bool connect = false}) async {
    final text = connect && _found != null ? _found! : await _clipboard();
    if (!mounted || text.isEmpty) return;
    setState(() {
      _key.text = text;
      _found = null;
      _paste = false;
    });
    if (connect) await _connect();
  }

  void _consented() {
    context.readModel.updateSettings((s) => s.keyConsentAt = DateTime.now());
    _go(_haveKey ? _Step.entry : _Step.guide);
  }

  /// "이미 키가 있어요": the guide is skipped, the consents are not.
  bool _haveKey = false;

  void _start({required bool haveKey}) {
    _haveKey = haveKey;
    if (context.readModel.settings.keyConsentAt != null) return _go(haveKey ? _Step.entry : _Step.guide);
    _go(_Step.consent);
  }

  Future<void> _open(Uri u) async {
    try {
      await Links.openInApp(u);
    } catch (_) {
      if (mounted) showMessage(context, tr('브라우저를 열지 못했어요.'));
    }
  }

  Future<void> _openStudio() async {
    try {
      // Google blocks its sign-in inside embedded web views: the browser itself.
      await Links.open(OnboardingKeyGuide.studio);
    } catch (_) {
      if (mounted) showMessage(context, tr('브라우저를 열지 못했어요.'));
    }
  }

  Future<void> _connect() async {
    if (_checking) return;
    final key = _key.text.trim();
    if (!_keyShape.hasMatch(key)) return _show(KeyResult.format);
    setState(() => _checking = true);
    final model = context.readModel;
    KeyResult result;
    try {
      final engine = GeminiEngine(key, client: KeyFlow.debugClient);
      await engine.verifyKey();
      await model.secureStore.set(key, SecretKey.geminiAPIKey);
      model.updateSettings((s) => s.engine = EngineKind.gemini);
      _model = engine.currentModel;
      result = KeyResult.ok;
    } on LLMError catch (e) {
      result = switch (e.kind) {
        LLMErrorKind.invalidKey => KeyResult.invalid,
        LLMErrorKind.network => KeyResult.network,
        _ when (e.detail ?? '').toLowerCase().contains('location') => KeyResult.region,
        _ => KeyResult.busy,
      };
    } catch (_) {
      result = KeyResult.busy;
    }
    if (!mounted) return;
    setState(() => _checking = false);
    model.track('gemini_key', {'result': result.name});
    _show(result);
  }

  void _show(KeyResult r) {
    r == KeyResult.ok ? Haptics.win() : Haptics.wrong();
    _result = r;
    _go(_Step.result);
  }

  Future<void> _onDevice() async {
    final model = context.readModel;
    if (model.modelProgress == null && !ModelManager.isInstalled) {
      final ok = await confirmDialog(
        context,
        title: tr('번역 모델을 받을까요?'),
        message: tr('{0}를 내려받아요. 모바일 데이터를 쓸 수 있으니 Wi-Fi에서 받는 걸 권장해요. 중간에 멈춰도 이어서 받아요.', [StorageMeter.format(ModelManager.approximateBytes)]),
        confirm: tr('받기'),
      );
      if (!ok || !mounted) return;
      unawaited(model.downloadModel().then((_) => model.showBanner(AppBanner(tr('번역 모델을 설치했어요.'))), onError: (Object _) {
        model.showBanner(AppBanner(tr('모델을 내려받지 못했어요. 다시 시도하면 이어서 받아요.'), actionTitle: tr('설정')));
      }));
    } else if (ModelManager.isInstalled) {
      model.updateSettings((s) => s.engine = EngineKind.onDevice);
    }
    if (mounted) Navigator.pop(context, KeyOutcome.onDevice);
  }

  Future<void> _notify() async {
    final push = await context.readModel.notifyWhenOpen('vinylo_ai', source: 'key_flow');
    if (!mounted) return;
    setState(() {});
    showMessage(context, push ? tr('준비되면 알림으로 알려드릴게요.') : tr('신청해 뒀어요. 알림이 꺼져 있어서 앱에서 알려드릴게요.'));
  }

  @override
  Widget build(BuildContext context) {
    final step = _steps.last;
    final asked = context.model.waitingFor.contains('vinylo_ai');
    final Widget page = switch (step) {
      _Step.why => KeyWhyView(
          expanded: _noKey,
          notifyRequested: asked,
          onDevice: ModelManager.isSupported,
          onMakeKey: () => _start(haveKey: false),
          onHaveKey: () => _start(haveKey: true),
          onToggle: () => setState(() => _noKey = !_noKey),
          onOnDevice: _onDevice,
          onNotify: _notify,
          onSaveOnly: widget.adding ? () => Navigator.pop(context, KeyOutcome.saveOnly) : null,
        ),
      _Step.consent => KeyConsentView(
          age18: _age,
          dataUse: _data,
          terms: _terms,
          onToggle: (i) => setState(() {
            if (i < 0) {
              _age = _data = _terms = !(_age && _data && _terms);
            } else if (i == 0) {
              _age = !_age;
            } else if (i == 1) {
              _data = !_data;
            } else {
              _terms = !_terms;
            }
          }),
          onDetail: (i) => _open(i == 1 ? VinyloLinks.geminiDataUse : VinyloLinks.geminiTerms),
          onNext: _consented,
          onUnder18: () => _go(_Step.under18),
        ),
      _Step.guide => OnboardingKeyGuide(embedded: true, onOpened: () => _go(_Step.entry), onHaveKey: () => _go(_Step.entry)),
      _Step.entry => _entry(context),
      _Step.result => KeyResultView(
          result: _result,
          model: _model,
          adding: widget.adding,
          onPrimary: () => switch (_result) {
            KeyResult.ok => Navigator.pop(context, KeyOutcome.connected),
            KeyResult.format => _return(_Step.entry),
            KeyResult.invalid => _openStudio().then((_) {
                if (mounted) _return(_Step.entry);
              }),
            KeyResult.region => _onDevice(),
            KeyResult.network || KeyResult.busy => () {
                _return(_Step.entry);
                _connect();
              }(),
          },
          onSecondary: () => _result == KeyResult.format ? _return(_Step.guide) : _return(_Step.entry),
        ),
      _Step.under18 => Under18View(onDevice: ModelManager.isSupported, notifyRequested: asked, onOnDevice: _onDevice, onNotify: _notify),
    };
    final ok = step == _Step.result && _result == KeyResult.ok;
    return PopScope<KeyOutcome>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        ok ? Navigator.pop(context, KeyOutcome.connected) : _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            OnboardingHeader(step: step == _Step.under18 ? 2 : step.index + 1, total: 5, onBack: ok ? null : _back),
            Expanded(child: page),
          ]),
        ),
      ),
    );
  }

  Widget _entry(BuildContext context) {
    final t = context.theme;
    final found = _found;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(keepWords(tr('복사한 키를 붙여넣어 주세요')),
                  style: TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w800, letterSpacing: 0, color: t.textPrimary)),
              const SizedBox(height: 22),
              if (found != null || _paste) ...[
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  decoration: BoxDecoration(color: t.marker, borderRadius: BorderRadius.circular(14), border: Border.all(color: t.brandInk.withValues(alpha: 0.6))),
                  child: Row(children: [
                    Icon(Icons.content_paste_rounded, size: 22, color: t.brandInk),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(found != null ? tr('복사한 키를 찾았어요') : tr('복사한 내용이 있어요'), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
                        if (found != null) Text('••••${found.substring(found.length - 4)}', style: TextStyle(fontSize: 13, color: t.textSecondary)),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _checking ? null : () => _pasteKey(connect: true),
                      style: FilledButton.styleFrom(
                        backgroundColor: t.accent,
                        foregroundColor: t.onAccent,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(tr('이 키로 연결'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
              ],
              OutlinedField(
                controller: _key,
                hint: tr('API 키 입력'),
                obscure: true,
                onChanged: (_) => setState(() {}),
                suffix: IconButton(
                  tooltip: tr('붙여넣기'),
                  icon: Icon(Icons.content_paste, size: 20, color: t.textTertiary),
                  onPressed: _pasteKey,
                ),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Icon(Icons.lock_outline_rounded, size: 15, color: t.textTertiary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(keepWords(tr('키는 이 폰의 보안 저장소에만 저장되고 Vinylo 서버로 보내지 않아요')), style: TextStyle(letterSpacing: 0, fontSize: 12.5, color: t.textTertiary)),
                ),
              ]),
              if (_checking) const Padding(padding: EdgeInsets.only(top: 24), child: Center(child: CircularProgressIndicator())),
            ]),
          ),
        ),
        TextButton(
          onPressed: _checking ? null : () => _return(_Step.guide),
          child: Text(tr('키 만드는 법 보기'), style: TextStyle(fontSize: 13.5, color: t.textTertiary)),
        ),
        PrimaryButton(tr('연결하기'), onPressed: _key.text.trim().isEmpty || _checking ? null : _connect),
      ]),
    );
  }
}
