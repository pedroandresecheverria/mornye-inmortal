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
  final Duration start, end;
  final Color color;
  final Duration? position;

  @override
  ConsumerState<LyricGapIndicator> createState() => _LyricGapIndicatorState();
}

class _LyricGapIndicatorState extends ConsumerState<LyricGapIndicator>
    with SingleTickerProviderStateMixin {
  final _breathe = DecorativePhase(const Duration(milliseconds: 2600));
  late final _exitCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );

  @override
  void dispose() {
    _breathe.dispose();
    _exitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Duration pos = widget.position ?? ref.watch(playbackPositionProvider);
    final progress = syncedLyricSegmentProgress(
      position: pos,
      start: widget.start,
      end: widget.end,
    );
    final remMs = (widget.end - pos).inMilliseconds;
    if (widget.position == null && remMs <= 220) {
      if (!_exitCtrl.isAnimating && _exitCtrl.value == 0.0) _exitCtrl.forward();
    } else if (_exitCtrl.value > 0.0 && remMs > 380) {
      _exitCtrl.value = 0.0;
    }

    final reduce = MediaQuery.disableAnimationsOf(context);
    final animate = ref.watch(playbackPlayingProvider) &&
        !ref.watch(playbackLoadingProvider) &&
        !reduce &&
        widget.position == null &&
        pos >= widget.start &&
        pos < widget.end;
    if (animate && TickerMode.valuesOf(context).enabled && _exitCtrl.value < 1.0) {
      _breathe.start();
    } else {
      _breathe.stop();
    }
    final mornye = context.isMornye;

    return Semantics(
      label: context.l10n.nowPlayingInstrumental,
      value: '${(progress * 100).round()}%',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: AnimatedBuilder(
          animation: Listenable.merge([_breathe, _exitCtrl]),
          builder: (context, _) {
            final exitT = _exitCtrl.value;
            if (exitT >= 0.995) return const SizedBox(width: 52, height: 16);

            final wave = (!animate || reduce)
                ? 0.5
                : (0.5 - 0.5 * math.cos(2 * math.pi * _breathe.value));
            // Expansion y contraccion bien visible y simetrica desde Alignment.center (0.80 <-> 1.16)
            final idleScale = 0.80 + 0.36 * wave;

            // Ultima expansion (1.22) y encogimiento limpio hasta 0
            final double scale;
            if (exitT <= 0.0) {
              scale = idleScale;
            } else if (exitT < 0.30) {
              final up = Curves.easeOut.transform(exitT / 0.30);
              scale = idleScale + (1.22 - idleScale) * up;
            } else {
              final down = Curves.easeInCubic.transform((exitT - 0.30) / 0.70);
              scale = 1.22 * (1.0 - down);
            }

            return SizedBox(
              width: 52,
              height: 16,
              child: Center(
                child: Transform.scale(
                  alignment: Alignment.center,
                  scale: scale.clamp(0.0, 1.3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 6.5),
                        CustomPaint(
                          size: const Size(10.5, 10.5),
                          painter: _CenterDotPainter(
                            fill: (progress * 3.0 - i).clamp(0.0, 1.0),
                            blendPlus: mornye,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CenterDotPainter extends CustomPainter {
  const _CenterDotPainter({required this.fill, required this.blendPlus});
  final double fill;
  final bool blendPlus;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = (0.25 + 0.75 * Curves.easeInOut.transform(fill)).clamp(0.0, 1.0);
    canvas.drawCircle(
      size.center(Offset.zero),
      size.width * 0.5,
      Paint()
        ..isAntiAlias = true
        ..blendMode = (blendPlus && fill < 0.96) ? BlendMode.plus : BlendMode.srcOver
        ..color = Colors.white.withValues(alpha: alpha),
    );
  }

  @override
  bool shouldRepaint(covariant _CenterDotPainter old) =>
      old.fill != fill || old.blendPlus != blendPlus;
}
