import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/providers/library_collections_provider.dart';
import 'package:mornye/providers/music_player_provider.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/widgets/mornye_playback_button.dart';

class MornyePlayerFavoriteButton extends ConsumerStatefulWidget {
  const MornyePlayerFavoriteButton({
    super.key,
    required this.mediaItem,
    this.compact = false,
    this.color,
    this.iconSize,
    this.padding = const EdgeInsets.all(8),
  });

  final MediaItem mediaItem;
  final bool compact;
  final Color? color;
  final double? iconSize;
  final EdgeInsetsGeometry padding;

  @override
  ConsumerState<MornyePlayerFavoriteButton> createState() =>
      _MornyePlayerFavoriteButtonState();
}

class _MornyePlayerFavoriteButtonState
    extends ConsumerState<MornyePlayerFavoriteButton> {
  bool _saving = false;

  Future<void> _toggle() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final provider = playerCollectionTrackProvider(widget.mediaItem);
      if (ref.read(provider).hasError) ref.invalidate(provider);
      final track = await ref.read(provider.future);
      if (!mounted) return;
      await ref.read(libraryCollectionsProvider.notifier).toggleLoved(track);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.snackbarError(context.friendlyError(error)),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = ref
        .watch(playerCollectionTrackProvider(widget.mediaItem))
        .value;
    final loved = ref.watch(
      libraryCollectionsProvider.select(
        (state) => track != null && state.isLoved(track),
      ),
    );
    final tooltip = loved
        ? context.l10n.trackOptionRemoveFromLoved
        : context.l10n.trackOptionAddToLoved;

    if (!context.isMornye) {
      return Semantics(
        toggled: loved,
        child: MornyePlaybackButton(
          icon: loved ? CupertinoIcons.star_fill : CupertinoIcons.star,
          tooltip: tooltip,
          color: widget.color ?? Theme.of(context).colorScheme.onSurface,
          iconSize: widget.iconSize ?? 24.0,
          padding: widget.padding,
          onPressed: _saving ? null : _toggle,
        ),
      );
    }

    return Semantics(
      button: true,
      toggled: loved,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _saving ? null : _toggle,
          child: SizedBox.square(
            dimension: 36,
            child: Center(
              child: RepaintBoundary(
                child: SizedBox.square(
                  dimension: 30,
                  child: CustomPaint(
                    size: const Size.square(30),
                    painter: _AppleStarCirclePainter(active: loved),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AppleStarCirclePainter extends CustomPainter {
  const _AppleStarCirclePainter({required this.active});

  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final center = Offset(w * 0.5, w * 0.5);
    final outerR = w * 0.365;
    final innerR = outerR * 0.385;
    final scale = w / 30.0;
    final starPath = _buildSharpStarPath(
      center: Offset(center.dx, center.dy + outerR * 0.03),
      outerRadius: outerR,
      innerRadius: innerR,
      tipRadius: 0.52 * scale,
      valleyRadius: 0.95 * scale,
    );

    if (active) {
      final fillPaint = Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.fill
        ..color = Colors.white.withValues(alpha: 0.94);
      canvas.drawPath(starPath, fillPaint);
      final edgePaint = Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.35
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.94);
      canvas.drawPath(starPath, edgePaint);
    } else {
      final strokePaint = Paint()
        ..isAntiAlias = true
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.85
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.88);
      canvas.drawPath(starPath, strokePaint);
    }
  }

  Path _buildSharpStarPath({
    required Offset center,
    required double outerRadius,
    required double innerRadius,
    required double tipRadius,
    required double valleyRadius,
  }) {
    const numPoints = 5;
    final pts = <Offset>[];
    for (var i = 0; i < numPoints * 2; i++) {
      final r = i.isEven ? outerRadius : innerRadius;
      final angle = -math.pi / 2 + i * math.pi / numPoints;
      pts.add(
        Offset(
          center.dx + r * math.cos(angle),
          center.dy + r * math.sin(angle),
        ),
      );
    }
    final path = Path();
    final n = pts.length;
    for (var i = 0; i < n; i++) {
      final prev = pts.elementAt((i - 1 + n) % n);
      final curr = pts.elementAt(i);
      final next = pts.elementAt((i + 1) % n);
      final v1 = prev - curr;
      final v2 = next - curr;
      final len1 = v1.distance;
      final len2 = v2.distance;
      final rad = i.isEven ? tipRadius : valleyRadius;
      final d = math.min(rad, math.min(len1, len2) * 0.34);
      final p1 = curr + (v1 / len1) * d;
      final p2 = curr + (v2 / len2) * d;
      if (i == 0) {
        path.moveTo(p1.dx, p1.dy);
      } else {
        path.lineTo(p1.dx, p1.dy);
      }
      path.quadraticBezierTo(curr.dx, curr.dy, p2.dx, p2.dy);
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _AppleStarCirclePainter oldDelegate) =>
      oldDelegate.active != active;
}
