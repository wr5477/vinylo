import 'package:flutter/material.dart';

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/platform_services.dart';
import '../app/theme.dart';
import 'phrase/cinema_widgets.dart' show lineTimecode;
import 'phrase/phrase_share_card.dart';
import 'phrase_box.dart' show showsReading;
import 'share_image.dart';

/// Shares one saved line as a picture (QA #76): a look, with or without translation and
/// pronunciation, then the photos, Instagram or another app.
Future<void> showPhraseShare(BuildContext context, {required String songID, required int index}) => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.theme.background,
      showDragHandle: true,
      builder: (_) => PhraseShareView(songID: songID, index: index),
    );

class PhraseShareView extends StatefulWidget {
  final String songID;
  final int index;
  const PhraseShareView({super.key, required this.songID, required this.index});
  @override
  State<PhraseShareView> createState() => _PhraseShareViewState();
}

class _PhraseShareViewState extends State<PhraseShareView> {
  final _boundary = GlobalKey();
  var _style = ShareCardStyle.caption;
  var _translation = true;
  var _cover = true;
  late var _reading = showsReading(context.readModel, widget.songID);
  late var _tone = seedTone(widget.songID);

  @override
  void initState() {
    super.initState();
    _readTone();
  }

  Future<void> _readTone() async {
    final path = context.readModel.collection.song(widget.songID)?.coverPath;
    if (path == null) return;
    try {
      final tone = await coverTone(await CoverStore.file(path).readAsBytes());
      if (mounted) setState(() => _tone = tone);
    } catch (_) {
      // The generated cover's colour stays.
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final song = model.collection.song(widget.songID);
    final target = model.targetFor(widget.songID).code;
    final skipped = model.translationSkipped(widget.songID);
    final translation = skipped ? null : model.collection.translationText(widget.songID, widget.index, target);
    final reading = skipped ? '' : (model.collection.readingText(widget.songID, widget.index, target) ?? '').trim();
    final line = model.collection.line(widget.songID, widget.index);
    final content = ShareCardContent(
      lines: [line?.text ?? ''],
      translations: [?translation],
      readings: [reading],
      songTitle: song?.title ?? tr('삭제된 노래'),
      artist: song?.artist ?? '',
      songID: widget.songID,
      coverPath: song?.coverPath,
      timecode: lineTimecode(line?.start),
      tone: _tone,
    );
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: PhraseShareSheet(
          content: content,
          preview: StoryPreview(
            boundary: _boundary,
            child: PhraseShareCard(content: content, style: _style, showTranslation: _translation, showReading: _reading && reading.isNotEmpty, showCover: _cover),
          ),
          actions: ShareImageBar(boundary: _boundary),
          style: _style,
          showTranslation: _translation,
          showReading: _reading,
          hasTranslation: translation != null,
          hasReading: reading.isNotEmpty,
          onStyle: (s) => setState(() => _style = s),
          onTranslation: (v) => setState(() => _translation = v),
          onReading: (v) => setState(() => _reading = v),
          showCover: _cover,
          onCover: (v) => setState(() => _cover = v),
        ),
      ),
    );
  }
}
