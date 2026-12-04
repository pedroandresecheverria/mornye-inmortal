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
  final _pulse = DecorativePhase(const Duration(milliseconds: 2400));
  late final _exitCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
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
    if (widget.position == null && remMs <= 260) {
      if (!_exitCtrl.isAnimating && _exitCtrl.value == 0.0) _exitCtrl.forward();
    } else if (_exitCtrl.value > 0.0 && remMs > 420) {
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
            final t = _exitCtrl.value;
            if (t >= 0.995) return const SizedBox(width: 44, height: 14);
            final br = (!animate || reduce) ? 0.0 : (0.5 - 0.5 * math.cos(2 * math.pi * _pulse.value));
            // Se encogen ~15% mas (0.78) y se expanden +5% mas (1.13)
            final liveBase = 0.78 + 0.35 * br;
            // Al final: NO desaparece suave con fade, hace una ultima expansion fuerte (1.20) y se encoge hasta 0 desapareciendo
            final double dotScale;
            if (t <= 0.0) {
              dotScale = liveBase;
            } else if (t < 0.34) {
              final up = Curves.easeOutCubic.transform(t / 0.34);
              dotScale = liveBase + (1.20 - liveBase) * up;
            } else {
              final down = Curves.easeInBack.transform((t - 0.34) / 0.66).clamp(0.0, 1.0);
              dotScale = 1.20 * (1.0 - down);
            }
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 6.0),
                  SizedBox.square(
                    dimension: 13.0,
                    child: Center(
                      child: Transform.scale(
                        alignment: Alignment.center,
                        scale: dotScale.clamp(0.0, 1.3),
                        child: CustomPaint(
                          size: const Size(10.5, 10.5),
                          painter: _DotP((progress * 3 - i).clamp(0.0, 1.0), mornye),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DotP extends CustomPainter {
  const _DotP(this.fill, this.plus);
  final double fill;
  final bool plus;
  @override
  void paint(Canvas c, Size s) {
    final a = (0.28 + 0.72 * Curves.easeOut.transform(fill)).clamp(0.0, 1.0);
    c.drawCircle(
      s.center(Offset.zero),
      s.width * 0.5,
      Paint()
        ..isAntiAlias = true
        ..blendMode = (plus && fill < 0.96) ? BlendMode.plus : BlendMode.srcOver
        ..color = Colors.white.withValues(alpha: a),
    );
  }
  @override
  bool shouldRepaint(covariant _DotP o) => o.fill != fill || o.plus != plus;
}
