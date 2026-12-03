import 'dart:io';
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
    duration: const Duration(seconds: 60),
  )..repeat();

  ui.FragmentProgram? _program;
  ui.Image? _bakedTex;
  int _gen = 0;

  static const _galaxyFilter = ColorFilter.matrix(<double>[
     2.25, -0.92, -0.09, 0, -28.0,
    -0.28,  1.62, -0.09, 0, -28.0,
    -0.28, -0.92,  2.42, 0, -28.0,
     0.00,  0.00,  0.00, 1,   0.0,
  ]);

  @override
  void initState() {
    super.initState();
    _loadShader();
    _bake();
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
    if (oldWidget.artUri != widget.artUri) _bake();
  }

  Future<void> _bake() async {
    final token = ++_gen;
    final uri = widget.artUri;
    if (uri == null) {
      _bakedTex?.dispose();
      if (mounted) setState(() => _bakedTex = null);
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

      const sz = 128.0;
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, sz, sz));
      final p = Paint()
        ..colorFilter = _galaxyFilter
        ..imageFilter = ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16, tileMode: TileMode.mirror)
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
      final prev = _bakedTex;
      setState(() => _bakedTex = baked);
      prev?.dispose();
    } catch (_) {}
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _bakedTex?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prog = _program;
    final tex = _bakedTex;
    if (prog == null || tex == null) {
      return const ColoredBox(color: Color(0xFF07090D));
    }
    return RepaintBoundary(
      child: CustomPaint(
        painter: _TwistGalaxyPainter(program: prog, texture: tex, repaint: _ctrl),
        size: Size.infinite,
      ),
    );
  }
}

class _TwistGalaxyPainter extends CustomPainter {
  _TwistGalaxyPainter({
    required this.program,
    required this.texture,
    required Animation<double> repaint,
  })  : _anim = repaint,
        super(repaint: repaint);

  final ui.FragmentProgram program;
  final ui.Image texture;
  final Animation<double> _anim;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = program.fragmentShader();
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, _anim.value * 60.0);
    shader.setImageSampler(0, texture);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _TwistGalaxyPainter old) =>
      old.program != program || old.texture != texture;
}
