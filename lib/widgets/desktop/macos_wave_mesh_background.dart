import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mornye/theme/cover_palette.dart';

class MacosWaveMeshBackground extends StatefulWidget {
  const MacosWaveMeshBackground({super.key, required this.artUri});
  final Uri? artUri;

  @override
  State<MacosWaveMeshBackground> createState() => _MacosWaveMeshBackgroundState();
}

class _MacosWaveMeshBackgroundState extends State<MacosWaveMeshBackground>
    with SingleTickerProviderStateMixin {
  ui.FragmentProgram? _program;
  late final Ticker _ticker;
  double _time = 0.0;
  Duration? _lastElapsed;

  List<Color> _colors = const [
    Color(0xFF0E4D45),
    Color(0xFF9E3B18),
    Color(0xFF143554),
    Color(0xFF1A6B4A),
  ];

  @override
  void initState() {
    super.initState();
    _loadShader();
    _resolveColors();
    _ticker = createTicker((elapsed) {
      final dt = _lastElapsed == null
          ? 0.016
          : (elapsed - _lastElapsed!).inMicroseconds / 1000000.0;
      _lastElapsed = elapsed;
      if (mounted) {
        setState(() => _time += dt.clamp(0.0, 0.05));
      }
    })..start();
  }

  Future<void> _loadShader() async {
    try {
      final p = await ui.FragmentProgram.fromAsset('assets/shaders/macos_wave_mesh.frag');
      if (mounted) setState(() => _program = p);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant MacosWaveMeshBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artUri != widget.artUri) _resolveColors();
  }

  Color _boost(Color c, double hueShift, double light) {
    final h = HSLColor.fromColor(c);
    if (h.saturation < 0.08) {
      return HSLColor.fromAHSL(1, 0, 0, light.clamp(0.08, 0.24)).toColor();
    }
    return HSLColor.fromAHSL(
      1,
      (h.hue + hueShift) % 360,
      (h.saturation * 1.45).clamp(0.55, 0.92),
      light.clamp(0.14, 0.44),
    ).toColor();
  }

  Future<void> _resolveColors() async {
    final uri = widget.artUri?.toString();
    if (uri == null || uri.isEmpty) return;
    try {
      final path = uri.startsWith('file://') ? Uri.parse(uri).toFilePath() : uri;
      final file = File(path);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 24, targetHeight: 24);
        final frame = await codec.getNextFrame();
        final img = frame.image;
        final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        img.dispose();
        if (bd != null && mounted) {
          final px = bd.buffer.asUint8List();
          Color bestIn(int x0, int y0, int x1, int y1, Color fallback) {
            double bestScore = -1;
            Color best = fallback;
            for (int y = y0; y < y1; y++) {
              for (int x = x0; x < x1; x++) {
                final i = (y * 24 + x) * 4;
                final c = Color.fromARGB(255, px[i], px[i + 1], px[i + 2]);
                final h = HSLColor.fromColor(c);
                if (h.lightness < 0.12 || h.lightness > 0.85) continue;
                final score = h.saturation * (1.0 - (h.lightness - 0.48).abs());
                if (score > bestScore) {
                  bestScore = score;
                  best = c;
                }
              }
            }
            return best;
          }
          final c1 = bestIn(0, 0, 12, 12, const Color(0xFF0E4D6E));
          final c2 = bestIn(12, 0, 24, 14, const Color(0xFF9C6B30));
          final c3 = bestIn(0, 12, 12, 24, const Color(0xFF0A2E46));
          final c4 = bestIn(10, 8, 22, 22, const Color(0xFF17668C));
          setState(() {
            _colors = [
              _boost(c1, 0, 0.30),
              _boost(c2, 0, 0.32),
              _boost(c3, 0, 0.14),
              _boost(c4, 0, 0.28),
            ];
          });
          return;
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_program == null) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 600),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_colors[0], _colors[1], _colors[2]],
          ),
        ),
      );
    }
    return CustomPaint(
      painter: _WaveMeshPainter(program: _program!, time: _time, colors: _colors),
      size: Size.infinite,
    );
  }
}

class _WaveMeshPainter extends CustomPainter {
  const _WaveMeshPainter({
    required this.program,
    required this.time,
    required this.colors,
  });
  final ui.FragmentProgram program;
  final double time;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = program.fragmentShader();
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, time);
    var idx = 3;
    for (final c in colors) {
      shader.setFloat(idx++, c.r);
      shader.setFloat(idx++, c.g);
      shader.setFloat(idx++, c.b);
      shader.setFloat(idx++, 1.0);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _WaveMeshPainter old) =>
      old.time != time || old.colors != colors;
}
