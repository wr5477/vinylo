import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../covers.dart';
import 'caption_widgets.dart';

// Line share card (QA #76, factory stage 1). A 9:16 card laid out at 360×640 logical pixels and
// rendered at pixelRatio 3 → 1080×1920 PNG for Instagram stories. Three looks, so people are not
// stuck with one fixed box (the main complaint about Spotify's lyric cards).

enum ShareCardStyle {
  album('앨범색'),
  caption('영화 자막'),
  paper('종이');

  final String label;
  const ShareCardStyle(this.label);
}

/// Logical size of the card; render with pixelRatio 3 for 1080×1920.
const shareCardSize = Size(360, 640);

/// Up to 4 consecutive lines may be shared at once (lyrics copyright: never the whole song).
const shareMaxLines = 4;

class ShareCardContent {
  final List<String> lines;
  final List<String> translations;
  final List<String> readings;
  final String songTitle;
  final String artist;
  final String songID;
  final Widget? cover;
  final Color tone;

  const ShareCardContent({
    required this.lines,
    this.translations = const [],
    this.readings = const [],
    required this.songTitle,
    required this.artist,
    required this.songID,
    this.cover,
    required this.tone,
  });

  Widget coverWidget({double radius = 4}) => cover ?? GeneratedCover(seed: songID, label: songTitle, radius: radius);
}

class PhraseShareCard extends StatelessWidget {
  final ShareCardContent content;
  final ShareCardStyle style;
  final bool showTranslation;
  final bool showReading;

  const PhraseShareCard({super.key, required this.content, required this.style, this.showTranslation = true, this.showReading = false});

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
        size: shareCardSize,
        child: switch (style) {
          ShareCardStyle.album => _AlbumCard(this),
          ShareCardStyle.caption => _CaptionCard(this),
          ShareCardStyle.paper => _PaperCard(this),
        },
      );

  /// Sizes the line text by how much there is, so 1 short line fills the card and 4 still fit.
  double lineSize(double big, double small) {
    final chars = content.lines.fold<int>(0, (a, l) => a + l.length);
    final t = ((chars - 30) / 120).clamp(0.0, 1.0);
    return big + (small - big) * t;
  }
}

/// Readable text colour on [bg].
Color _on(Color bg) => bg.computeLuminance() > 0.45 ? const Color(0xFF16171B) : Colors.white;

class _Wordmark extends StatelessWidget {
  final Color color;
  const _Wordmark(this.color);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color, border: Border.all(color: color.withValues(alpha: 0.4), width: 3)),
          child: Center(child: Container(width: 3, height: 3, decoration: BoxDecoration(shape: BoxShape.circle, color: color == Colors.white ? Colors.black : Colors.white))),
        ),
        const SizedBox(width: 6),
        Text('Vinylo', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: color)),
      ]);
}

// ── 1. Album colour: gradient from the cover's tone, big bold line (Spotify-like, but ours). ──

class _AlbumCard extends StatelessWidget {
  final PhraseShareCard c;
  const _AlbumCard(this.c);

  @override
  Widget build(BuildContext context) {
    // A grey cover would give a dull card: fall back to a deep blue-violet.
    final raw = HSLColor.fromColor(c.content.tone);
    final tone = raw.saturation < 0.15 ? const Color(0xFF4B4FA8) : c.content.tone;
    final hsl = HSLColor.fromColor(tone);
    final top = hsl.withLightness((hsl.lightness * 1.05).clamp(0.25, 0.62)).withSaturation((hsl.saturation * 0.9).clamp(0.2, 0.75)).toColor();
    final bottom = hsl.withLightness((hsl.lightness * 0.45).clamp(0.08, 0.3)).toColor();
    final fg = _on(top);
    final sub = fg.withValues(alpha: 0.72);
    final size = c.lineSize(30, 21);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [top, bottom])),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 90, 28, 90),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 16, offset: Offset(0, 6))]),
              child: c.content.coverWidget(radius: 6),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.content.songTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: fg)),
                const SizedBox(height: 2),
                Text(c.content.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: sub)),
              ]),
            ),
          ]),
          const Spacer(),
          for (final (i, l) in c.content.lines.indexed) ...[
            Text(l, style: TextStyle(fontSize: size, height: 1.22, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: fg)),
            if (c.showReading && i < c.content.readings.length && c.content.readings[i].isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 2), child: Text(c.content.readings[i], style: TextStyle(fontSize: 13, color: sub))),
            const SizedBox(height: 6),
          ],
          if (c.showTranslation && c.content.translations.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(width: 28, height: 2, color: fg.withValues(alpha: 0.5)),
            const SizedBox(height: 12),
            for (final tr in c.content.translations)
              Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(tr, style: TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w500, color: sub))),
          ],
          const Spacer(),
          _Wordmark(fg),
        ]),
      ),
    );
  }
}

// ── 2. Film caption: blurred cover as the scene, letterbox, white line + yellow translation. ──

class _CaptionCard extends StatelessWidget {
  final PhraseShareCard c;
  const _CaptionCard(this.c);

  @override
  Widget build(BuildContext context) {
    final tone = c.content.tone;
    final size = c.lineSize(22, 17);
    return Stack(fit: StackFit.expand, children: [
      const ColoredBox(color: Colors.black),
      // Scene: the cover, huge and blurred, with a vignette; clipped so the letterbox stays black.
      Positioned(
        left: 0,
        right: 0,
        top: 40,
        bottom: 40,
        child: ClipRect(
          child: Stack(fit: StackFit.expand, children: [
            Transform.scale(
              scale: 1.9,
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: FittedBox(fit: BoxFit.cover, child: SizedBox(width: 300, height: 300, child: c.content.coverWidget(radius: 0))),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
                  Colors.black.withValues(alpha: 0.35),
                  Color.alphaBlend(Colors.black.withValues(alpha: 0.35), tone).withValues(alpha: 0.35),
                  Colors.black.withValues(alpha: 0.88),
                ], stops: const [0, 0.45, 1]),
              ),
            ),
          ]),
        ),
      ),
      // Film grain-ish top info.
      Positioned(
        left: 24,
        right: 24,
        top: 92,
        child: Row(children: [
          Text('${c.content.songTitle}  ·  ${c.content.artist}'.toUpperCase(),
              style: TextStyle(fontSize: 10.5, letterSpacing: 1.6, fontWeight: FontWeight.w600, color: Colors.white.withValues(alpha: 0.7))),
        ]),
      ),
      // Subtitles in the lower third.
      Positioned(
        left: 24,
        right: 24,
        bottom: 150,
        child: Column(children: [
          for (final (i, l) in c.content.lines.indexed) ...[
            Text(l, textAlign: TextAlign.center, style: TextStyle(fontSize: size, height: 1.3, fontWeight: FontWeight.w600, color: Colors.white, shadows: _shadow)),
            if (c.showReading && i < c.content.readings.length && c.content.readings[i].isNotEmpty)
              Text(c.content.readings[i], textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.65), shadows: _shadow)),
            if (c.showTranslation && i < c.content.translations.length)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 10),
                child: Text(c.content.translations[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: size * 0.78, height: 1.3, fontWeight: FontWeight.w500, color: CaptionTokens.subtitleYellow, shadows: _shadow)),
              )
            else
              const SizedBox(height: 10),
          ],
        ]),
      ),
      const Positioned(left: 0, right: 0, bottom: 100, child: Center(child: _Wordmark(Colors.white))),
    ]);
  }
}

const _shadow = [Shadow(color: Color(0xCC000000), blurRadius: 8, offset: Offset(0, 1))];

// ── 3. Paper: the gallery's printed-spread look. Cover pasted like a photo, ink text. ──

const _paper = Color(0xFFF6F3EC);
const _ink = Color(0xFF26231F);
const _inkSoft = Color(0xFF7A746A);

class _PaperCard extends StatelessWidget {
  final PhraseShareCard c;
  const _PaperCard(this.c);

  @override
  Widget build(BuildContext context) {
    final size = c.lineSize(25, 18);
    TextStyle mono(double s, {Color color = _inkSoft}) => TextStyle(fontSize: s, letterSpacing: 0.6, color: color, fontFeatures: const [ui.FontFeature.tabularFigures()]);
    final now = DateTime.now();
    return ColoredBox(
      color: _paper,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 88, 28, 90),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Vinylo · saved line', style: mono(11)),
            const Spacer(),
            Text('${now.year}.${now.month.toString().padLeft(2, '0')}.${now.day.toString().padLeft(2, '0')}', style: mono(11)),
          ]),
          const SizedBox(height: 6),
          Container(height: 1, color: _ink.withValues(alpha: 0.7)),
          const SizedBox(height: 36),
          // The cover, pasted on with tape, a little crooked.
          Transform.rotate(
            angle: -0.04,
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 132,
                height: 132,
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 10, offset: Offset(2, 4))]),
                child: c.content.coverWidget(radius: 0),
              ),
              Positioned(
                top: -8,
                left: 44,
                child: Transform.rotate(angle: 0.08, child: Container(width: 46, height: 16, color: const Color(0xFFE9DFC8).withValues(alpha: 0.85))),
              ),
            ]),
          ),
          const SizedBox(height: 28),
          Text('“', style: TextStyle(fontSize: 44, height: 0.8, fontWeight: FontWeight.w800, color: _ink.withValues(alpha: 0.25))),
          for (final (i, l) in c.content.lines.indexed) ...[
            Text(l, style: TextStyle(fontSize: size, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: _ink)),
            if (c.showReading && i < c.content.readings.length && c.content.readings[i].isNotEmpty) Text(c.content.readings[i], style: mono(12.5)),
            const SizedBox(height: 4),
          ],
          if (c.showTranslation && c.content.translations.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final tr in c.content.translations) Text(tr, style: const TextStyle(fontSize: 15.5, height: 1.45, color: _inkSoft)),
          ],
          const Spacer(),
          Container(height: 1, color: _ink.withValues(alpha: 0.25)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Text('${c.content.songTitle} · ${c.content.artist}', maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(11.5, color: _ink))),
            const _Wordmark(_ink),
          ]),
        ]),
      ),
    );
  }
}

// ─────────────── Share preview sheet ───────────────

/// Body of the share bottom sheet: preview, style picker, toggles and the three actions.
/// Stateless: the caller keeps [style]/[showTranslation]/[showReading] and renders [cardKey]'s
/// RepaintBoundary to PNG (see share_card.dart's _share for the existing render path).
class PhraseShareSheet extends StatelessWidget {
  final ShareCardContent content;
  final ShareCardStyle style;
  final bool showTranslation;
  final bool showReading;
  final bool hasReading;
  final bool instagramAvailable;
  final GlobalKey? cardKey;
  final ValueChanged<ShareCardStyle> onStyle;
  final ValueChanged<bool> onTranslation;
  final ValueChanged<bool> onReading;
  final VoidCallback? onSave;
  final VoidCallback? onInstagram;
  final VoidCallback? onMore;

  const PhraseShareSheet({
    super.key,
    required this.content,
    required this.style,
    required this.onStyle,
    required this.onTranslation,
    required this.onReading,
    this.showTranslation = true,
    this.showReading = false,
    this.hasReading = false,
    this.instagramAvailable = true,
    this.cardKey,
    this.onSave,
    this.onInstagram,
    this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final card = RepaintBoundary(
      key: cardKey,
      child: PhraseShareCard(content: content, style: style, showTranslation: showTranslation, showReading: showReading),
    );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(tr('문장 공유'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: t.textPrimary)),
      const SizedBox(height: 16),
      // Preview at 60%: 216×384.
      Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: t.isDark ? 0.5 : 0.18), blurRadius: 24, offset: const Offset(0, 10))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(width: shareCardSize.width * 0.6, height: shareCardSize.height * 0.6, child: FittedBox(child: card)),
        ),
      ),
      const SizedBox(height: 18),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final s in ShareCardStyle.values) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: _StyleChip(style: s, tone: content.tone, on: s == style, onTap: () => onStyle(s))),
      ]),
      const SizedBox(height: 12),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _Toggle(label: tr('번역'), on: showTranslation, onTap: () => onTranslation(!showTranslation)),
        if (hasReading) ...[const SizedBox(width: 8), _Toggle(label: tr('발음'), on: showReading, onTap: () => onReading(!showReading))],
      ]),
      const SizedBox(height: 20),
      Divider(color: t.stroke, height: 1),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        _Action(icon: Icons.download_rounded, label: tr('사진 저장'), onTap: onSave),
        if (instagramAvailable) _Action(icon: Icons.camera_alt_outlined, label: tr('인스타 스토리'), instagram: true, onTap: onInstagram),
        _Action(icon: Icons.more_horiz_rounded, label: tr('더보기'), onTap: onMore),
      ]),
    ]);
  }
}

class _StyleChip extends StatelessWidget {
  final ShareCardStyle style;
  final Color tone;
  final bool on;
  final VoidCallback onTap;
  const _StyleChip({required this.style, required this.tone, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final swatch = switch (style) {
      ShareCardStyle.album => BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [tone, Color.alphaBlend(Colors.black.withValues(alpha: 0.6), tone)])),
      ShareCardStyle.caption => const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A3D45), Colors.black])),
      ShareCardStyle.paper => BoxDecoration(shape: BoxShape.circle, color: _paper, border: Border.all(color: const Color(0xFFD9D2C3))),
    };
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          color: on ? t.surfaceRaised : Colors.transparent,
          border: Border.all(color: on ? t.textPrimary : t.stroke, width: on ? 1.5 : 1),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 22,
            height: 22,
            decoration: swatch,
            child: style == ShareCardStyle.caption
                ? const Center(child: Text('Aa', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: CaptionTokens.subtitleYellow)))
                : null,
          ),
          const SizedBox(width: 6),
          Text(tr(style.label), style: TextStyle(fontSize: 12.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? t.textPrimary : t.textSecondary)),
        ]),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _Toggle({required this.label, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), color: on ? t.marker : Colors.transparent, border: Border.all(color: on ? t.brandInk : t.stroke)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(on ? Icons.check_rounded : Icons.add_rounded, size: 14, color: on ? t.brandInk : t.textTertiary),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: on ? t.brandInk : t.textSecondary)),
        ]),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool instagram;
  final VoidCallback? onTap;
  const _Action({required this.icon, required this.label, this.instagram = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: instagram ? null : t.surfaceRaised,
              gradient: instagram
                  ? const LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight, colors: [Color(0xFFFEDA75), Color(0xFFFA7E1E), Color(0xFFD62976), Color(0xFF962FBF), Color(0xFF4F5BD5)])
                  : null,
            ),
            child: Icon(icon, size: 24, color: instagram ? Colors.white : t.textPrimary),
          ),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: t.textSecondary)),
        ]),
      ),
    );
  }
}

// ─────────────── Cover tone ───────────────

/// The average colour of an image's middle, slightly saturated: the "album colour" of a cover.
/// Decode at 24×24, so it is cheap enough to run when the sheet opens.
Future<Color> coverTone(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: 24, targetHeight: 24);
  final frame = await codec.getNextFrame();
  final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
  frame.image.dispose();
  if (data == null) return const Color(0xFF3A3D45);
  var r = 0, g = 0, b = 0, n = 0;
  for (var i = 0; i < data.lengthInBytes; i += 4) {
    final pr = data.getUint8(i), pg = data.getUint8(i + 1), pb = data.getUint8(i + 2);
    final mx = [pr, pg, pb].reduce((a, c) => a > c ? a : c), mn = [pr, pg, pb].reduce((a, c) => a < c ? a : c);
    // Skip near-grey pixels so a white border does not wash the tone out.
    if (mx - mn < 18 && n > 0) continue;
    r += pr;
    g += pg;
    b += pb;
    n++;
  }
  if (n == 0) return const Color(0xFF3A3D45);
  final avg = HSLColor.fromColor(Color.fromARGB(255, r ~/ n, g ~/ n, b ~/ n));
  return avg.withSaturation((avg.saturation * 1.2).clamp(0.0, 0.85)).toColor();
}

/// Tone of a generated cover (no image): its first disc colour.
Color seedTone(String songID) => CoverPainter(seed: songID).colors.$1;
