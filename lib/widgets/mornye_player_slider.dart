import 'dart:ui' show lerpDouble;
import 'package:material_ui/material_ui.dart';
import 'package:mornye/theme/mornye_theme.dart';

class MornyePlayerSlider extends StatefulWidget {
  static const double horizontalInset = 0;

  const MornyePlayerSlider({
    super.key,
    required this.value,
    this.max = 1.0,
    required this.activeColor,
    required this.inactiveColor,
    this.trackHeight = 7.25,
    this.height = 20,
    this.inset = horizontalInset,
    this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final double value;
  final double max;
  final Color activeColor;
  final Color inactiveColor;
  final double trackHeight;
  final double height;
  final double inset;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;

  @override
  State<MornyePlayerSlider> createState() => _MornyePlayerSliderState();
}

class _MornyePlayerSliderState extends State<MornyePlayerSlider>
    with SingleTickerProviderStateMixin {
  late final AnimationController _expandCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    reverseDuration: const Duration(milliseconds: 260),
  );

  double _dragStartX = 0.0;
  double _dragStartVal = 0.0;
  double? _scrubVal;

  double get _safeMax => widget.max <= 0 ? 1.0 : widget.max;

  @override
  void dispose() {
    _expandCtrl.dispose();
    super.dispose();
  }

  double _dxToValue(double dx, double width) {
    final trackW = (width - widget.inset * 2).clamp(1.0, double.infinity);
    return ((dx - widget.inset) / trackW).clamp(0.0, 1.0) * _safeMax;
  }

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onChanged != null;
    final current = (_scrubVal ?? widget.value).clamp(0.0, _safeMax);
    final fraction = (current / _safeMax).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final trackW = (w - widget.inset * 2).clamp(1.0, double.infinity);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: interactive ? (_) => _expandCtrl.forward() : null,
          onTapCancel: interactive ? () => _expandCtrl.reverse() : null,
          onTapUp: interactive
              ? (d) {
                  final v = _dxToValue(d.localPosition.dx, w);
                  widget.onChangeStart?.call(v);
                  widget.onChanged?.call(v);
                  widget.onChangeEnd?.call(v);
                  _expandCtrl.forward().then((_) {
                    if (mounted) _expandCtrl.reverse();
                  });
                }
              : null,
          onHorizontalDragStart: interactive
              ? (d) {
                  _dragStartX = d.localPosition.dx;
                  _dragStartVal = widget.value.clamp(0.0, _safeMax);
                  setState(() => _scrubVal = _dragStartVal);
                  _expandCtrl.forward();
                  widget.onChangeStart?.call(_dragStartVal);
                }
              : null,
          onHorizontalDragUpdate: interactive
              ? (d) {
                  final delta = (d.localPosition.dx - _dragStartX) / trackW;
                  final next = (_dragStartVal + delta * _safeMax).clamp(
                    0.0,
                    _safeMax,
                  );
                  setState(() => _scrubVal = next);
                  widget.onChanged?.call(next);
                }
              : null,
          onHorizontalDragEnd: interactive
              ? (_) {
                  final endVal = (_scrubVal ?? widget.value).clamp(
                    0.0,
                    _safeMax,
                  );
                  setState(() => _scrubVal = null);
                  _expandCtrl.reverse();
                  widget.onChangeEnd?.call(endVal);
                }
              : null,
          onHorizontalDragCancel: interactive
              ? () {
                  final endVal = (_scrubVal ?? widget.value).clamp(
                    0.0,
                    _safeMax,
                  );
                  setState(() => _scrubVal = null);
                  _expandCtrl.reverse();
                  widget.onChangeEnd?.call(endVal);
                }
              : null,
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: AnimatedBuilder(
              animation: _expandCtrl,
              builder: (context, _) => CustomPaint(
                painter: _AppleTranslucentSliderPainter(
                  fraction: fraction,
                  expand: Curves.easeOutCubic.transform(_expandCtrl.value),
                  baseHeight: widget.trackHeight,
                  inset: widget.inset,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AppleTranslucentSliderPainter extends CustomPainter {
  const _AppleTranslucentSliderPainter({
    required this.fraction,
    required this.expand,
    required this.baseHeight,
    required this.inset,
  });

  final double fraction;
  final double expand;
  final double baseHeight;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final trackW = (size.width - inset * 2).clamp(0.0, double.infinity);
    if (trackW <= 0) return;
    final h = baseHeight + 4.2 * expand;
    final top = (size.height - h) / 2;
    final trackRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(inset, top, trackW, h),
      Radius.circular(h / 2),
    );
    final fillW = (trackW * fraction.clamp(0.0, 1.0)).clamp(0.0, trackW);
    canvas.save();
    canvas.clipRRect(trackRRect);
    if (fillW > 0.2) {
      canvas.drawRect(
        Rect.fromLTWH(inset, top, fillW, h),
        Paint()
          ..isAntiAlias = true
          ..blendMode = BlendMode.plus
          ..color = Colors.white.withValues(alpha: 0.40 + 0.44 * expand),
      );
    }
    if (fillW < trackW) {
      canvas.drawRect(
        Rect.fromLTWH(inset + fillW, top, trackW - fillW, h),
        Paint()
          ..isAntiAlias = true
          ..blendMode = BlendMode.plus
          ..color = Colors.white.withValues(alpha: 0.15 + 0.07 * expand),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AppleTranslucentSliderPainter old) =>
      old.fraction != fraction || old.expand != expand;
}
