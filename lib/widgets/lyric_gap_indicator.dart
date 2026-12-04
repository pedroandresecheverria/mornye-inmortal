import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/providers/music_player_provider.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/utils/synced_lyrics_scroll.dart';
import 'package:mornye/widgets/decorative_phase.dart';

class LyricGapIndicator extends ConsumerStatefulWidget {
  const LyricGapIndicator({
    super.key,
    required this.start,
    required this.end,
    required this.color,
    this.position,
  });

  final Duration start;
  final Duration end;
  final Color color;
  final Duration? position;

  @override
  ConsumerState<LyricGapIndicator> createState() => _LyricGapIndicatorState();
}

class _LyricGapIndicatorState extends ConsumerState<LyricGapIndicator> {
  final _pulse = DecorativePhase(const Duration(milliseconds: 1350));

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Duration position =
        widget.position ?? ref.watch(playbackPositionProvider);
    final progress = syncedLyricSegmentProgress(
      position: position,
      start: widget.start,
      end: widget.end,
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final animate =
        ref.watch(playbackPlayingProvider) &&
        !ref.watch(playbackLoadingProvider) &&
        !reduceMotion &&
        widget.position == null &&
        position >= widget.start &&
        position < widget.end;
    if (animate && TickerMode.valuesOf(context).enabled) {
      _pulse.start();
    } else {
      _pulse.stop();
    }
    final mornye = context.isMornye;
    return Semantics(
      label: context.l10n.nowPlayingInstrumental,
      value: '${(progress * 100).round()}%',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < 3; index++) ...[
              if (index > 0) const SizedBox(width: 9),
              AnimatedBuilder(
                animation: _pulse,
                builder: (context, child) {
                  if (reduceMotion || widget.position != null || !animate) {
                    return child!;
                  }
                  final phase = (_pulse.value * 2 * math.pi) - (index * 0.85);
                  final wave = math.max(0.0, math.sin(phase));
                  return Transform.translate(
                    offset: Offset(0, -6.5 * (wave * wave)),
                    child: Transform.scale(scale: 1.0 + 0.22 * wave, child: child),
                  );
                },
                child: CustomPaint(
                  size: const Size(11, 11),
                  painter: _AppleGapDotPainter(
                    fill: (progress * 3 - index).clamp(0.0, 1.0),
                    color: widget.color,
                    blendPlus: mornye,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AppleGapDotPainter extends CustomPainter {
  const _AppleGapDotPainter({
    required this.fill,
    required this.color,
    required this.blendPlus,
  });

  final double fill;
  final Color color;
  final bool blendPlus;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = 0.28 + 0.72 * fill;
    final p = Paint()
      ..isAntiAlias = true
      ..blendMode = (blendPlus && fill < 0.95) ? BlendMode.plus : BlendMode.srcOver
      ..color = color.withValues(alpha: alpha);
    canvas.drawCircle(size.center(Offset.zero), size.width * 0.5, p);
  }

  @override
  bool shouldRepaint(covariant _AppleGapDotPainter old) =>
      old.fill != fill || old.color != color || old.blendPlus != blendPlus;
}
