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
  final _pulse = DecorativePhase(const Duration(milliseconds: 2500));
  late final _exitCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
  );

  @override
  void dispose() {
    _pulse.dispose();
    _exitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Duration pos = widget.position ?? ref.watch(playbackPositionProvider);
    final progress = syncedLyricSegmentProgress(position: pos, start: widget.start, end: widget.end);
    final remMs = (widget.end - pos).inMilliseconds;
    if (widget.position == null && remMs <= 80) {
      if (!_exitCtrl.isAnimating && _exitCtrl.value == 0.0) _exitCtrl.forward();
    } else if (_exitCtrl.value > 0.0 && remMs > 240) {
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
        child: AnimatedBuilder(
          animation: Listenable.merge([_pulse, _exitCtrl]),
          builder: (context, _) {
            final exitT = Curves.easeInCubic.transform(_exitCtrl.value);
            if (exitT >= 0.995) return const SizedBox(width: 54, height: 15);
            final breathe = (!animate || reduce) ? 0.0 : (0.5 - 0.5 * math.cos(2 * math.pi * _pulse.value));
            // Tamaño real (11.5px), crecimiento sutil 20% menor (0.94 -> 1.08) clavado en su centro!
            final dotScale = (0.94 + 0.14 * breathe) * (1.0 - exitT);
            return Opacity(
              opacity: (1.0 - exitT).clamp(0.0, 1.0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 9.5),
                    SizedBox.square(
                      dimension: 13.5,
                      child: Center(
                        child: Transform.scale(
                          alignment: Alignment.center,
                          scale: dotScale,
                          child: CustomPaint(
                            size: const Size(11.5, 11.5),
                            painter: _DotP((progress * 3 - i).clamp(0.0, 1.0), widget.color, mornye),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DotP extends CustomPainter {
  const _DotP(this.fill, this.color, this.plus);
  final double fill;
  final Color color;
  final bool plus;
  @override
  void paint(Canvas c, Size s) {
    c.drawCircle(
      s.center(Offset.zero),
      s.width * 0.5,
      Paint()
        ..isAntiAlias = true
        ..blendMode = (plus && fill < 0.95) ? BlendMode.plus : BlendMode.srcOver
        ..color = color.withValues(alpha: 0.28 + 0.72 * Curves.easeOut.transform(fill)),
    );
  }
  @override
  bool shouldRepaint(covariant _DotP o) => o.fill != fill || o.color != color || o.plus != plus;
}
