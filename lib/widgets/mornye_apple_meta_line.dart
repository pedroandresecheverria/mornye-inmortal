import 'package:mornye/widgets/player_playback_controls.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mornye/widgets/audio_quality_badges.dart';

class MornyeAppleMetaLine extends StatelessWidget {
  const MornyeAppleMetaLine({
    super.key,
    this.genre,
    this.releaseDate,
    this.isDolby = false,
    this.tier = 0,
    this.lossy,
  });
  final String? genre, releaseDate, lossy;
  final bool isDolby;
  final int tier;
  static final _yr = RegExp(r'(\d{4})');
  static final _splitRe = RegExp(r'\s*[;,/|]\s*');

  factory MornyeAppleMetaLine.fromTracks({
    String? genre,
    String? releaseDate,
    required Iterable<
      ({
        String? format,
        String? path,
        int? bitDepth,
        int? sampleRate,
        int? bitrate,
      })
    >
    files,
  }) {
    var dolby = false, hi = false, ll = false;
    String? lossyLbl;
    const llSet = {
      'flac',
      'alac',
      'wav',
      'aiff',
      'aif',
      'ape',
      'wv',
      'dsf',
      'dff',
    };
    const dolbySet = {'eac3', 'ec3', 'e-ac-3', 'ac4', 'ac-4', 'atmos', 'mlp'};
    for (final f in files) {
      final raw =
          (f.format?.trim().isNotEmpty == true
                  ? f.format!.trim()
                  : (f.path ?? '').split('.').last)
              .toLowerCase();
      final pExt = (f.path ?? '').split('.').last.toLowerCase();
      if (dolbySet.contains(raw) ||
          dolbySet.contains(pExt) ||
          raw.contains('eac3') ||
          raw.contains('atmos')) {
        dolby = true;
        continue;
      }
      final isAlac =
          (raw == 'm4a' || pExt == 'm4a') &&
          (f.bitDepth ?? 0) >= 16 &&
          (f.bitrate == null || f.bitrate! > 380);
      if (llSet.contains(raw) || llSet.contains(pExt) || isAlac) {
        ll = true;
        if (((f.bitDepth ?? 0) > 16 && (f.sampleRate ?? 0) > 48000) ||
            (f.sampleRate ?? 0) >= 88200)
          hi = true;
      } else if (lossyLbl == null && raw.isNotEmpty && raw.length <= 5) {
        lossyLbl = raw == 'm4a' ? 'AAC' : raw.toUpperCase();
      }
    }
    return MornyeAppleMetaLine(
      genre: genre,
      releaseDate: releaseDate,
      isDolby: dolby,
      tier: hi ? 2 : (ll ? 1 : 0),
      lossy: (dolby || ll) ? null : lossyLbl,
    );
  }

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final fg = light
        ? Colors.black.withValues(alpha: 0.56)
        : Colors.white.withValues(alpha: 0.54);
    final st = light
        ? TextStyle(
            fontSize: 11.8,
            fontWeight: FontWeight.w600,
            color: fg,
            height: 1.15,
          )
        : TextStyle(
            fontSize: 11.8,
            fontWeight: FontWeight.w600,
            height: 1.15,
            foreground: Paint()
              ..blendMode = BlendMode.plus
              ..color = Colors.white.withValues(alpha: 0.52),
          );
    final items = <Widget>[];
    void add(Widget w) {
      if (items.isNotEmpty)
        items.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Text('•', style: st),
          ),
        );
      items.add(w);
    }

    final firstGenre = (genre ?? '')
        .split(_splitRe)
        .map((s) => s.trim())
        .firstWhere((s) => s.isNotEmpty, orElse: () => '');
    if (firstGenre.isNotEmpty) add(Text(firstGenre, style: st));
    final ym = releaseDate == null ? null : _yr.firstMatch(releaseDate!);
    if (ym != null) add(Text(ym.group(1)!, style: st));
    if (isDolby)
      add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DolbyAtmosLogo(color: fg, size: const Size(14, 9.4)),
            const SizedBox(width: 4),
            Text('Dolby Atmos', style: st),
          ],
        ),
      );
    if (tier > 0) {
      add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size(13.6, 8.2),
              painter: AppleLosslessTripleWavePainter(color: fg),
            ),
            const SizedBox(width: 4),
            Text(tier == 2 ? 'Hi-Res Lossless' : 'Lossless', style: st),
          ],
        ),
      );
    } else if (lossy != null) {
      add(Text(lossy!, style: st));
    }
    return items.isEmpty
        ? const SizedBox.shrink()
        : Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: items,
          );
  }
}
