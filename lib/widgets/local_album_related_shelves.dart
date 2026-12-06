import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mornye/models/library_database_models.dart';
import 'package:mornye/providers/download_history_provider.dart';
import 'package:mornye/providers/library_browse_provider.dart';
import 'package:mornye/providers/local_library_provider.dart';
import 'package:mornye/providers/settings_provider.dart';
import 'package:mornye/screens/downloaded_album_screen.dart';
import 'package:mornye/screens/library_artist_screen.dart';
import 'package:mornye/screens/library_mix_screen.dart';
import 'package:mornye/screens/local_album_screen.dart';
import 'package:mornye/services/library_database.dart';
import 'package:mornye/services/sqlite_helpers.dart' show normalizeLookupText;
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/utils/adaptive_layout.dart';
import 'package:mornye/utils/genre_tags.dart';
import 'package:mornye/widgets/cached_cover_image.dart';

typedef _RelatedReq = ({String album, String artist, String genre});

final _localAlbumRelatedProvider = FutureProvider.autoDispose
    .family<({List<LibraryBrowseEntry> moreBy, List<LibraryBrowseEntry> similar}), _RelatedReq>((ref, req) async {
  final includeLocal = ref.watch(settingsProvider.select((s) => s.localLibraryEnabled));
  ref.watch(downloadHistoryProvider.select((s) => s.loadedIndexVersion));
  if (includeLocal) {
    ref.watch(localLibraryProvider.select((s) => s.loadedIndexVersion));
  }
  final sep = ref.watch(settingsProvider.select((s) => s.metadataSeparators.genre));
  final curAlbum = normalizeLookupText(req.album);
  final curArtist = normalizeLookupText(req.artist);

  final moreBy = <LibraryBrowseEntry>[];
  if (req.artist.trim().isNotEmpty) {
    final res = await LibraryDatabase.instance.getQueueAlbumPageResult(
      QueueLibraryDbQuery(
        albumArtist: req.artist.trim(),
        includeSingleTrackAlbums: true,
        combineAlbumSources: true,
        includeLocal: includeLocal,
        sortMode: 'year-desc',
        limit: 16,
      ),
    );
    final seen = <String>{};
    for (final r in res.rows) {
      final e = LibraryBrowseEntry.fromRow(r, isArtist: false);
      final n = normalizeLookupText(e.name);
      final a = normalizeLookupText(e.artist);
      if (a == curArtist && n == curAlbum) continue;
      if (seen.add('$a|$n')) moreBy.add(e);
      if (moreBy.length >= 12) break;
    }
  }

  final similar = <LibraryBrowseEntry>[];
  if (req.genre.trim().isNotEmpty) {
    final wanted = {
      for (final g in splitGenreTag(req.genre, separator: sep)) normalizeLookupText(g),
    }..remove('');
    if (wanted.isNotEmpty) {
      final allGenreRows = await LibraryDatabase.instance.getQueueGenreRows(includeLocal: includeLocal);
      final rawTags = <String>{};
      for (final r in allGenreRows) {
        final raw = (r['genre'] as String?)?.trim() ?? '';
        if (raw.isEmpty) continue;
        final parts = splitGenreTag(raw, separator: sep).map(normalizeLookupText);
        if (parts.any(wanted.contains)) rawTags.add(raw.toLowerCase());
      }
      if (rawTags.isNotEmpty) {
        final res = await LibraryDatabase.instance.getQueueAlbumPageResult(
          QueueLibraryDbQuery(
            includeSingleTrackAlbums: true,
            combineAlbumSources: true,
            genreTags: rawTags.toList(growable: false),
            includeLocal: includeLocal,
            limit: 48,
          ),
        );
        final seen = <String>{};
        for (final r in res.rows) {
          final e = LibraryBrowseEntry.fromRow(r, isArtist: false);
          final n = normalizeLookupText(e.name);
          final a = normalizeLookupText(e.artist);
          if (a == curArtist) continue;
          if (seen.add('$a|$n')) similar.add(e);
          if (similar.length >= 12) break;
        }
      }
    }
  }
  return (moreBy: moreBy, similar: similar);
});

class LocalAlbumRelatedShelves extends ConsumerWidget {
  const LocalAlbumRelatedShelves({
    super.key,
    required this.albumName,
    required this.artistName,
    required this.genres,
  });

  final String albumName;
  final String artistName;
  final Iterable<String?> genres;

  static String _pickGenre(Iterable<String?> list) {
    final counts = <String, int>{};
    for (final g in list) {
      final v = g?.trim() ?? '';
      if (v.isNotEmpty) counts[v] = (counts[v] ?? 0) + 1;
    }
    if (counts.isEmpty) return '';
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  static void _openEntry(BuildContext context, LibraryBrowseEntry e) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => e.source == 'mixed'
            ? LibraryMixScreen.album(album: e)
            : e.source == 'local'
                ? LocalAlbumScreen(
                    albumName: e.name,
                    artistName: e.artist,
                    coverPath: e.cover,
                    loadTracks: () async => [
                      for (final r in await LibraryDatabase.instance.getQueueLocalAlbumTracksByKey(e.key))
                        LocalLibraryItem.fromJson(r),
                    ],
                  )
                : DownloadedAlbumScreen(
                    albumName: e.name,
                    artistName: e.artist,
                    coverUrl: e.cover,
                  ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final genre = _pickGenre(genres);
    final data = ref.watch(
      _localAlbumRelatedProvider((album: albumName, artist: artistName, genre: genre)),
    ).maybeWhen(data: (v) => v, orElse: () => null);
    if (data == null || (data.moreBy.isEmpty && data.similar.isEmpty)) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final isEs = Localizations.localeOf(context).languageCode == 'es';
    final moreTitle = isEs ? 'Más de $artistName' : 'More by $artistName';
    final likeTitle = isEs ? 'También te puede gustar' : 'You might also like';

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (data.moreBy.isNotEmpty)
              _ShelfSection(
                title: moreTitle,
                onTapHeader: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => LibraryArtistScreen(artist: artistName.trim())),
                ),
                entries: data.moreBy,
                showArtistSubtitle: false,
              ),
            if (data.similar.isNotEmpty)
              _ShelfSection(
                title: likeTitle,
                entries: data.similar,
                showArtistSubtitle: true,
              ),
          ],
        ),
      ),
    );
  }
}

class _ShelfSection extends StatelessWidget {
  const _ShelfSection({
    required this.title,
    required this.entries,
    required this.showArtistSubtitle,
    this.onTapHeader,
  });

  final String title;
  final List<LibraryBrowseEntry> entries;
  final bool showArtistSubtitle;
  final VoidCallback? onTapHeader;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final edge = wideListInset(context) + 20.0;
    const coverSz = 156.0;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cachePx = ((coverSz * dpr).round() + 63) ~/ 64 * 64;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(edge, 22, edge, 10),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTapHeader,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: cs.onSurface,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                if (onTapHeader != null) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, size: 24, color: cs.onSurfaceVariant),
                ],
              ],
            ),
          ),
        ),
        SizedBox(
          height: showArtistSubtitle ? coverSz + 54 : coverSz + 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: edge),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (context, i) {
              final e = entries[i];
              final cov = e.cover;
              return GestureDetector(
                onTap: () => LocalAlbumRelatedShelves._openEntry(context, e),
                child: SizedBox(
                  width: coverSz,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox.square(
                          dimension: coverSz,
                          child: cov != null && cov.isNotEmpty
                              ? (cov.startsWith('http')
                                    ? LocalOrNetworkCoverImage(
                                        url: cov,
                                        localCacheWidth: cachePx,
                                        networkCacheWidth: cachePx,
                                        placeholder: (_) => ColoredBox(color: cs.surfaceContainerHighest),
                                      )
                                    : Image.file(
                                        File(cov),
                                        fit: BoxFit.cover,
                                        cacheWidth: cachePx,
                                        errorBuilder: (_, _, _) => ColoredBox(
                                          color: cs.surfaceContainerHighest,
                                          child: Icon(Icons.album, color: cs.onSurfaceVariant),
                                        ),
                                      ))
                              : ColoredBox(
                                  color: cs.surfaceContainerHighest,
                                  child: Icon(Icons.album, size: 36, color: cs.onSurfaceVariant),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        e.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: cs.onSurface),
                      ),
                      if (showArtistSubtitle && e.artist.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          e.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
