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
    duration: const Duration(seconds: 28),
  )..repeat();

  ImageProvider? _provider;

  // Matriz: contraste 1.25 + saturacion 2.55 para efecto galaxia vivo de Apple Music macOS
  static const _galaxyFilter = ColorFilter.matrix(<double>[
     2.18, -0.89, -0.09, 0, -31.8,
    -0.27,  1.56, -0.09, 0, -31.8,
    -0.27, -0.89,  2.36, 0, -31.8,
     0.00,  0.00,  0.00, 1,   0.0,
  ]);

  @override
  void initState() {
    super.initState();
    _syncProvider();
  }

  @override
  void didUpdateWidget(covariant MacosWaveMeshBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artUri != widget.artUri) _syncProvider();
  }

  void _syncProvider() {
    final uri = widget.artUri;
    if (uri == null) {
      setState(() => _provider = null);
      return;
    }
    ImageProvider next;
    if (uri.scheme == 'file') {
      next = FileImage(File(uri.toFilePath()));
    } else if (uri.scheme == 'http' || uri.scheme == 'https') {
      next = NetworkImage(uri.toString());
    } else {
      next = FileImage(File(uri.toString()));
    }
    setState(() => _provider = ResizeImage(next, width: 160, height: 160));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prov = _provider;
    if (prov == null) return const ColoredBox(color: Color(0xFF0A0D12));
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF07090D)),
          ColorFiltered(
            colorFilter: _galaxyFilter,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 88, sigmaY: 88, tileMode: TileMode.mirror),
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (context, child) {
                  final a = _ctrl.value * 2 * math.pi;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      // Capa base oscura amplia
                      Transform.translate(
                        offset: Offset(math.cos(a) * 65, math.sin(a) * 50),
                        child: Transform.rotate(
                          angle: a,
                          child: Transform.scale(scale: 2.35, child: child),
                        ),
                      ),
                      // Capa galaxia en contra-rotacion con mezcla aditiva suave
                      Opacity(
                        opacity: 0.72,
                        child: Transform.translate(
                          offset: Offset(math.sin(a * 1.3) * -80, math.cos(a) * 65),
                          child: Transform.rotate(
                            angle: -a * 1.5 + 1.1,
                            child: Transform.scale(scale: 2.65, child: child),
                          ),
                        ),
                      ),
                      // Nucleo luminoso desplazado
                      Opacity(
                        opacity: 0.48,
                        child: Transform.translate(
                          offset: Offset(math.cos(a * 0.8 + 2.0) * 95, math.sin(a * 1.2) * -75),
                          child: Transform.rotate(
                            angle: a * 0.7 - 0.8,
                            child: Transform.scale(scale: 1.95, child: child),
                          ),
                        ),
                      ),
                    ],
                  );
                },
                child: Image(
                  image: prov,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          // Vineteado cinematografico suave para contraste cristalino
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
