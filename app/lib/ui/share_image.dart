import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app/i18n.dart';
import '../app/theme.dart';

/// The size every share picture is laid out at; saved three times as large, 1080 × 1920 (a story).
const storySize = Size(360, 640);

/// A share picture as a preview: laid out at [storySize] whatever the phone, and drawn from [boundary].
class StoryPreview extends StatelessWidget {
  final GlobalKey boundary;
  final Widget child;
  const StoryPreview({super.key, required this.boundary, required this.child});

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: storySize.aspectRatio,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: FittedBox(
            child: RepaintBoundary(
              key: boundary,
              // The phone's text size must not change the picture.
              child: SizedBox.fromSize(size: storySize, child: MediaQuery.withNoTextScaling(child: child)),
            ),
          ),
        ),
      );
}

/// 사진 저장 | 인스타그램 (when installed) | 더보기, for the picture in [boundary].
class ShareImageBar extends StatefulWidget {
  final GlobalKey boundary;
  const ShareImageBar({super.key, required this.boundary});
  @override
  State<ShareImageBar> createState() => _ShareImageBarState();
}

class _ShareImageBarState extends State<ShareImageBar> {
  static const _channel = MethodChannel('vinylo/share');
  bool _hasInstagram = false, _busy = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _channel.invokeMethod<bool>('hasInstagram').then((v) {
        if (mounted && v == true) setState(() => _hasInstagram = true);
      }, onError: (Object _) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Row(children: [
        _action(t, Icons.download_rounded, tr('사진 저장'), _save),
        if (_hasInstagram) _action(t, Icons.camera_alt_outlined, tr('인스타그램'), _instagram, instagram: true),
        _action(t, Icons.more_horiz_rounded, tr('더보기'), _shareSheet),
      ]),
    );
  }

  Widget _action(AppTheme t, IconData icon, String label, Future<void> Function(File) run, {bool instagram = false}) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _busy ? null : () => _run(run),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Opacity(
              opacity: _busy ? 0.4 : 1,
              child: Column(children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: instagram ? null : t.surfaceRaised,
                    gradient: instagram
                        ? const LinearGradient(
                            begin: Alignment.bottomLeft,
                            end: Alignment.topRight,
                            colors: [Color(0xFFFEDA75), Color(0xFFFA7E1E), Color(0xFFD62976), Color(0xFF962FBF), Color(0xFF4F5BD5)])
                        : null,
                  ),
                  child: Icon(icon, size: 24, color: instagram ? Colors.white : t.textPrimary),
                ),
                const SizedBox(height: 8),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: t.textSecondary)),
              ]),
            ),
          ),
        ),
      );

  /// Draws the picture to a PNG file, then hands it to [then].
  Future<void> _run(Future<void> Function(File) then) async {
    setState(() => _busy = true);
    try {
      final box = widget.boundary.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await box.toImage(pixelRatio: 1080 / storySize.width);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final dir = await getTemporaryDirectory();
      // A new name each time: gallery and Instagram cache by name.
      final f = File('${dir.path}/vinylo-${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(data!.buffer.asUint8List());
      await then(f);
    } catch (_) {
      _say(tr('이미지를 만들지 못했어요.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(File f) async {
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('saveImage', {'path': f.path});
        _say(tr('사진에 저장했어요'));
        return;
      } on PlatformException {
        // Android 9 and older: the share sheet instead of asking for the storage permission.
      }
    }
    await _shareSheet(f); // iOS: "Save Image" is in the share sheet.
  }

  Future<void> _instagram(File f) async {
    try {
      await _channel.invokeMethod<void>('instagram', {'path': f.path});
    } on PlatformException {
      await _shareSheet(f);
    }
  }

  Future<void> _shareSheet(File f) async {
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'image/png')]));
  }

  /// A snack bar would sit behind the sheet, so the sheet closes first.
  void _say(String text) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}

/// A sheet with one picture and the ways to share it.
/// [extra] goes between the picture and the buttons.
Future<void> showStoryShare(BuildContext context, Widget picture, {Widget? extra, AppTheme? theme}) => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: (theme ?? context.theme).background,
      showDragHandle: true,
      builder: (_) => AppThemeScope(theme: theme ?? context.theme, child: _StorySheet(picture, extra)),
    );

class _StorySheet extends StatefulWidget {
  final Widget picture;
  final Widget? extra;
  const _StorySheet(this.picture, this.extra);
  @override
  State<_StorySheet> createState() => _StorySheetState();
}

class _StorySheetState extends State<_StorySheet> {
  final _boundary = GlobalKey();

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.6,
              child: StoryPreview(boundary: _boundary, child: widget.picture),
            ),
            SizedBox(height: widget.extra == null ? 20 : 8),
            ?widget.extra,
            ShareImageBar(boundary: _boundary),
          ]),
        ),
      );
}
