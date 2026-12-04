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
  final _pulse = DecorativePhase(const Duration(milliseconds: 2800));
  late final _exitCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );

  @override
  void dispose() {
    _pulse.dispose();
    _exitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pos = widget.position ?? ref.watch(playbackPositionProvider);
    final progress = syncedLyricSegmentProgress(position: pos, start: widget.start, end: widget.end);
    final remMs = (widget.end - pos).inMilliseconds;
    if (widget.position == null && (remMs <= 280 || progress >= 0.92)) {
      if (!_exitCtrl.isAnimating && _exitCtrl.value == 0.0) _exitCtrl.forward();
    } else if (_exitCtrl.value > 0.0 && remMs > 450) {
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
    const stepX = 20.0;
    return Semantics(
      label: context.l10n.nowPlayingInstrumental,
      value: '${(progress * 100).round()}%',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: AnimatedBuilder(
          animation: Listenable.merge([_pulse, _exitCtrl]),
          builder: (context, _) {
            final exitT = Curves.easeOutCubic.transform(_exitCtrl.value);
            if (exitT >= 0.995) return const SizedBox(width: 51, height: 14);
            final br = (!animate || reduce) ? 0.0 : (0.5 - 0.5 * math.cos(2 * math.pi * _pulse.value));
            return Opacity(
              opacity: (1.0 - exitT).clamp(0.0, 1.0),
              child: Transform.scale(
                alignment: Alignment.centerLeft,
                scale: (0.96 + 0.12 * br) * (1.0 - 0.45 * exitT),
                child: SizedBox(
                  width: 51,
                  height: 14,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.centerLeft,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Transform.translate(
                          offset: Offset((i * stepX) + ((1 - i) * stepX * exitT), 0),
                          child: CustomPaint(
                            size: const Size(11, 11),
                            painter: _DotP(((progress / 0.92) * 3 - i).clamp(0.0, 1.0), widget.color, mornye),
                          ),
                        ),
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
        ..color = color.withValues(alpha: 0.26 + 0.74 * Curves.easeOut.transform(fill)),
    );
  }
  @override
  bool shouldRepaint(covariant _DotP o) => o.fill != fill || o.color != color || o.plus != plus;
}
