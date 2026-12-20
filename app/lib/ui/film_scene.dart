import 'package:flutter/material.dart';

import '../app/platform_services.dart';
import '../core/models.dart';
import 'covers.dart';

/// The out-of-focus picture behind the subtitles: the song's cover, or the generated disc.
class FilmBackdrop extends StatelessWidget {
  final Song? song;
  final String seed;

  /// How many pixels the cover is decoded to: fewer is softer, and cheaper than a blur filter
  /// on every card of a long list.
  final int focus;
  const FilmBackdrop({super.key, required this.song, required this.seed, this.focus = 96});

  @override
  Widget build(BuildContext context) {
    final path = song?.coverPath;
    final file = path == null ? null : CoverStore.file(path);
    final generated = FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(width: 300, height: 300, child: GeneratedCover(seed: seed, radius: 0)),
    );
    return Stack(fit: StackFit.expand, children: [
      const ColoredBox(color: Color(0xFF17181C)),
      if (file != null && file.existsSync())
        Image.file(
          file,
          fit: BoxFit.cover,
          cacheWidth: focus,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => generated,
        )
      else
        generated,
      // Darker towards the bottom, so the subtitles read on a bright cover too.
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x73000000), Color(0x40000000), Color(0xC7000000)],
            stops: [0, 0.4, 1],
          ),
        ),
      ),
    ]);
  }
}
