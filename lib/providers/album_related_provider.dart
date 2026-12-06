import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mornye/providers/library_browse_provider.dart';
import 'package:mornye/providers/library_collections_provider.dart';
import 'package:mornye/providers/library_genres_provider.dart';
import 'package:mornye/providers/library_song_reads.dart';
import 'package:mornye/providers/settings_provider.dart';
import 'package:mornye/services/library_database.dart';
import 'package:mornye/services/sqlite_helpers.dart' show normalizeLookupText;
import 'package:mornye/utils/genre_tags.dart';

const albumRelatedShelfLimit = 12;
const _genreAlbumsRead = 48;

LibraryBrowseRequest libraryArtistAlbumsRequest(String artist) => (
  artists: false,
  artist: artist,
  search: '',
  sort: 'year-desc',
  limit: albumRelatedShelfLimit + 4,
  completeness: null,
);

List<LibraryBrowseEntry> otherLibraryAlbums(
  Iterable<LibraryBrowseEntry> albums, {
  required String albumName,
  required String artist,
  bool skipArtist = false,
  int limit = albumRelatedShelfLimit,
}) {
  final currentName = normalizeLookupText(albumName);
  final currentArtist = normalizeLookupText(artist);
  final seen = <String>{};
  final kept = <LibraryBrowseEntry>[];
  for (final album in albums) {
    final name = normalizeLookupText(album.name);
    final albumArtist = normalizeLookupText(album.artist);
    if (albumArtist == currentArtist && (skipArtist || name == currentName)) {
      continue;
    }
    if (!seen.add('$albumArtist\u0000$name')) continue;
    kept.add(album);
    if (kept.length == limit) break;
  }
  return kept;
}

String? mostCommonGenre(Iterable<String?> genres) {
  final counts = <String, int>{};
  for (final genre in genres) {
    final value = genre?.trim() ?? '';
    if (value.isNotEmpty) counts.update(value, (n) => n + 1, ifAbsent: () => 1);
  }
  if (counts.isEmpty) return null;
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

class LibraryGenreAlbumsRequest {
  const LibraryGenreAlbumsRequest({
    required this.genre,
    required this.albumName,
    required this.artist,
  });

  final String genre;
  final String albumName;
  final String artist;

  @override
  bool operator ==(Object other) =>
      other is LibraryGenreAlbumsRequest &&
      other.genre == genre &&
      other.albumName == albumName &&
      other.artist == artist;

  @override
  int get hashCode => Object.hash(genre, albumName, artist);
}

final libraryGenreAlbumsProvider = FutureProvider.autoDispose
    .family<List<LibraryBrowseEntry>, LibraryGenreAlbumsRequest>((
      ref,
      request,
    ) async {
      final includeLocal = watchLibrarySongs(ref);
      final separator = ref.watch(
        settingsProvider.select((s) => s.metadataSeparators.genre),
      );
      final rows = await LibraryDatabase.instance.getGenreSpellings(
        includeLocal: includeLocal,
      );
      final tagsByGenre = libraryGenreTagsFromRows(rows, separator: separator);
      final tags = <String>{
        for (final name in splitGenreTag(request.genre, separator: separator))
          ...?tagsByGenre[normalizeLookupText(name)],
      };
      if (tags.isEmpty) return const [];
      final page = await LibraryDatabase.instance.getQueueAlbumPageResult(
        QueueLibraryDbQuery(
          includeSingleTrackAlbums: true,
          genreTags: tags.toList(growable: false),
          includeLocal: includeLocal,
          limit: _genreAlbumsRead,
        ),
      );
      final albums = [
        for (final row in page.rows)
          LibraryBrowseEntry.fromRow(row, isArtist: false),
      ];
      return otherLibraryAlbums(
        albums,
        albumName: request.albumName,
        artist: request.artist,
        skipArtist: true,
      );
    });

List<UserPlaylistCollection> playlistsWithTracks(
  Iterable<UserPlaylistCollection> playlists,
  Set<String> trackKeys, {
  int limit = albumRelatedShelfLimit,
}) {
  if (trackKeys.isEmpty) return const [];
  final found = [
    for (final playlist in playlists)
      if (trackKeys.where(playlist.containsTrackKey).length case final count
          when count > 0)
        (playlist: playlist, count: count),
  ];
  found.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0
        ? byCount
        : b.playlist.updatedAt.compareTo(a.playlist.updatedAt);
  });
  return [for (final entry in found.take(limit)) entry.playlist];
}
