import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';

class MacosWaveMeshBackground extends StatefulWidget {
  const MacosWaveMeshBackground({super.key, required this.artUri});
  final Uri? artUri;

  @override
  State<MacosWaveMeshBackground> createState() => _MacosWaveMeshBackgroundState();
}

class _MacosWaveMeshBackgroundState extends State<MacosWaveMeshBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 30),
  )..repeat();

  ui.Image? _bakedBlurred;
  int _gen = 0;

  static const _galaxyFilter = ColorFilter.matrix(<double>[
     2.18, -0.89, -0.09, 0, -31.8,
    -0.27,  1.56, -0.09, 0, -31.8,
    -0.27, -0.89,  2.36, 0, -31.8,
     0.00,  0.00,  0.00, 1,   0.0,
  ]);

  @override
  void initState() {
    super.initState();
    _bake();
  }

  @override
  void didUpdateWidget(covariant MacosWaveMeshBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artUri != widget.artUri) _bake();
  }

  Future<void> _bake() async {
    final token = ++_gen;
    final uri = widget.artUri;
    if (uri == null) {
      _bakedBlurred?.dispose();
      if (mounted) setState(() => _bakedBlurred = null);
      return;
    }
    try {
      final path = uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
      final file = File(path);
      if (!await file.exists()) return;
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96, targetHeight: 96);
      final frame = await codec.getNextFrame();
      final raw = frame.image;

      // Pre-hornear blur + saturacion UNA SOLA VEZ en 128x128 (0 gasto de GPU al animar!)
      const sz = 128.0;
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, sz, sz));
      final p = Paint()
        ..colorFilter = _galaxyFilter
        ..imageFilter = ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18, tileMode: TileMode.mirror)
        ..filterQuality = FilterQuality.medium;
      canvas.drawImageRect(
        raw,
        Rect.fromLTWH(0, 0, raw.width.toDouble(), raw.height.toDouble()),
        const Rect.fromLTWH(0, 0, sz, sz),
        p,
      );
      raw.dispose();
      final pic = rec.endRecording();
      final baked = await pic.toImage(128, 128);
      pic.dispose();

      if (token != _gen || !mounted) {
        baked.dispose();
        return;
      }
      final prev = _bakedBlurred;
      setState(() => _bakedBlurred = baked);
      prev?.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _bakedBlurred?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF07090D)),
          if (_bakedBlurred != null)
            CustomPaint(
              painter: _FastGalaxyPainter(image: _bakedBlurred!, repaint: _ctrl),
              size: Size.infinite,
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.center,
                radius: 1.15,
                colors: [
                  Colors.black.withValues(alpha: 0.14),
                  Colors.black.withValues(alpha: 0.46),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FastGalaxyPainter extends CustomPainter {
  _FastGalaxyPainter({required this.image, required Animation<double> repaint})
      : _anim = repaint,
        super(repaint: repaint);

  final ui.Image image;
  final Animation<double> _anim;

  @override
  void paint(Canvas canvas, Size size) {
    final a = _anim.value * 2 * math.pi;
    final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final maxSide = math.max(size.width, size.height);
    final basePaint = Paint()..filterQuality = FilterQuality.low;

    void drawLayer(double dx, double dy, double angle, double scale, double alpha) {
      canvas.save();
      canvas.translate(size.width / 2 + dx, size.height / 2 + dy);
      canvas.rotate(angle);
      final side = maxSide * scale;
      basePaint.color = Color.fromRGBO(255, 255, 255, alpha);
      canvas.drawImageRect(
        image,
        src,
        Rect.fromCenter(center: Offset.zero, width: side, height: side),
        basePaint,
      );
      canvas.restore();
    }

    drawLayer(math.cos(a) * 65, math.sin(a) * 50, a, 2.35, 1.0);
    drawLayer(math.sin(a * 1.3) * -80, math.cos(a) * 65, -a * 1.5 + 1.1, 2.65, 0.72);
    drawLayer(math.cos(a * 0.8 + 2.0) * 95, math.sin(a * 1.2) * -75, a * 0.7 - 0.8, 1.95, 0.48);
  }

  @override
  bool shouldRepaint(covariant _FastGalaxyPainter old) => old.image != image;
}
