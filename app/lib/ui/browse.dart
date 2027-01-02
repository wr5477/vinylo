import 'package:flutter/material.dart';

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/theme.dart';
import '../core/recommend.dart';
import 'coin_sheet.dart';
import 'recommend/recommend_widgets.dart';
import 'spotify_library.dart';

/// 둘러보기 (home E2, 1/3): a search box, the music app's lists, songs of the singers the user
/// keeps, and songs for their level, each row hidden when it has nothing. No words of explanation.
class BrowseView extends StatelessWidget {
  const BrowseView({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final model = context.model;
    final shelves = {for (final s in model.suggestedShelves) s.id: s};
    return ListView(
      padding: EdgeInsets.only(top: 4, bottom: 120 + MediaQuery.paddingOf(context).bottom),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Material(
            color: t.surface,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => startAddSong(context),
              child: SizedBox(
                height: 38,
                child: Row(children: [
                  const SizedBox(width: 12),
                  Icon(Icons.search_rounded, size: 18, color: t.textTertiary),
                  const SizedBox(width: 8),
                  Text(tr('곡·가수 검색'), style: TextStyle(fontSize: 14, color: t.textTertiary)),
                ]),
              ),
            ),
          ),
        ),
        const SpotifyShelf(),
        for (final id in const [Recommender.favorites, Recommender.fitting])
          if (shelves[id] case final s? when s.songs.isNotEmpty) RecommendShelf(s, compact: true),
      ],
    );
  }
}
