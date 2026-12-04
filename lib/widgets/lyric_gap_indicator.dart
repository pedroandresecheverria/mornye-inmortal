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
    with TickerProviderStateMixin {
  // Apple Music Sing / Beautiful Lyrics reverse-engineered 3.2s breathing cycle
  final _breathe = DecorativePhase(const Duration(milliseconds: 3200));
  late final _enterCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  )..forward();
  late final _exitCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void dispose() {
    _breathe.dispose();
    _enterCtrl.dispose();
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
    if (widget.position == null && remMs <= 240) {
      if (!_exitCtrl.isAnimating && _exitCtrl.value == 0.0) _exitCtrl.forward();
    } else if (_exitCtrl.value > 0.0 && remMs > 400) {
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
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: AnimatedBuilder(
          animation: Listenable.merge([_breathe, _enterCtrl, _exitCtrl]),
          builder: (context, _) {
            final exitT = _exitCtrl.value;
            if (exitT >= 0.995) return const SizedBox(width: 44, height: 14);

            // 1. Entrada elastica suave + respiracion sinusoidal del contenedor (0.88 <-> 1.06)
            final enterScale = Curves.easeOutBack.transform(_enterCtrl.value).clamp(0.0, 1.12);
            final wave = (!animate || reduce)
                ? 0.5
                : (0.5 - 0.5 * math.cos(2 * math.pi * _breathe.value));
            final idleScale = 0.88 + 0.18 * wave;

            // 2. Salida Apple Music: pequeño anticipation swell (hasta 1.12) y colapso elastico directo a 0
            final double containerScale;
            if (exitT <= 0.0) {
              containerScale = idleScale * enterScale;
            } else if (exitT < 0.28) {
              final up = Curves.easeOut.transform(exitT / 0.28);
              containerScale = idleScale + (1.12 - idleScale) * up;
            } else {
              final down = Curves.easeInCubic.transform((exitT - 0.28) / 0.72);
              containerScale = 1.12 * (1.0 - down);
            }

            return Transform.scale(
              alignment: Alignment.centerLeft,
              scale: containerScale.clamp(0.0, 1.25),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 6.0),
                    Builder(
                      builder: (_) {
                        // Progreso individual por punto (0..1) + micro-impulso suave mientras ese punto se llena
                        final seg = (progress * 3.0 - i).clamp(0.0, 1.0);
                        final activeBump = math.sin(seg * math.pi) * 0.09;
                        return Transform.scale(
                          alignment: Alignment.center,
                          scale: 1.0 + activeBump,
                          child: CustomPaint(
                            size: const Size(10.0, 10.0),
                            painter: _AppleSingDotPainter(
                              fill: seg,
                              blendPlus: mornye,
                            ),
                          ),
                        );
                      },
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

class _AppleSingDotPainter extends CustomPainter {
  const _AppleSingDotPainter({required this.fill, required this.blendPlus});
  final double fill;
  final bool blendPlus;

  @override
  void paint(Canvas canvas, Size size) {
    final eased = Curves.easeInOut.transform(fill);
    final alpha = (0.24 + 0.74 * eased).clamp(0.0, 1.0);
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
  bool shouldRepaint(covariant _AppleSingDotPainter old) =>
      old.fill != fill || old.blendPlus != blendPlus;
}
