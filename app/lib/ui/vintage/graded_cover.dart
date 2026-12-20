import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/platform_services.dart';
import '../covers.dart';
import 'vintage.dart';

/// The looks a cover gets on the vintage screens.
enum CoverGrade {
  sepia(Vintage.sepia),
  print(Vintage.print),
  dusty(Vintage.dusty);

  final ColorFilter filter;
  const CoverGrade(this.filter);
}

/// A stored cover with its grade already in the pixels, kept in Flutter's image cache: a long list
/// or a rack being flipped does not filter it again on every frame.
@immutable
class GradedImage extends ImageProvider<GradedImage> {
  final String path;
  final CoverGrade grade;
  final int width;
  const GradedImage(this.path, this.grade, {this.width = 360});

  @override
  Future<GradedImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(GradedImage key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async {
    final codec = await ui.instantiateImageCodec(await CoverStore.file(path).readAsBytes(), targetWidth: width);
    final source = (await codec.getNextFrame()).image;
    codec.dispose();
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImage(source, Offset.zero, Paint()..colorFilter = grade.filter);
    final picture = recorder.endRecording();
    final image = await picture.toImage(source.width, source.height);
    picture.dispose();
    source.dispose();
    return ImageInfo(image: image);
  }

  @override
  bool operator ==(Object other) => other is GradedImage && other.path == path && other.grade == grade && other.width == width;

  @override
  int get hashCode => Object.hash(path, grade, width);
}

/// A song's cover in a vintage look, filling its box; the drawn cover where none is stored.
class GradedCover extends StatelessWidget {
  final String? path;
  final String seed;

  /// The title on a drawn cover.
  final String? label;
  final CoverGrade grade;
  const GradedCover({super.key, required this.path, required this.seed, this.label, required this.grade});

  @override
  Widget build(BuildContext context) {
    final drawn = ColorFiltered(
      colorFilter: grade.filter,
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(width: 200, height: 200, child: GeneratedCover(seed: seed, label: label, radius: 0)),
      ),
    );
    if (path == null || !CoverStore.file(path!).existsSync()) return drawn;
    return Image(image: GradedImage(path!, grade), fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => drawn);
  }
}
