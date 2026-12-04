import 'package:flutter/rendering.dart';
import 'package:mornye/services/shell_navigation_service.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mornye/services/cover_cache_manager.dart';
import 'package:mornye/theme/mornye_theme.dart';

typedef _AlbumPal = ({Color top, Color bot, Color vibrant, bool light});
final Map<String, _AlbumPal> _palCache = {};
final ValueNotifier<({Color color, bool light})?> mornyeActiveAlbumTint =
    ValueNotifier(null);

Future<_AlbumPal> _sampleCoverPalette(
  String src, {
  required bool allowLight,
}) async {
  final cacheKey = '$src|$allowLight';
  if (_palCache[cacheKey] case final hit?) return hit;
  const def = (
    top: Color(0xFF191A1B),
    bot: Color(0xFF111213),
    vibrant: Color(0x9EFFFFFF),
    light: false,
  );
  final ImageProvider base =
      src.startsWith('http://') || src.startsWith('https://')
      ? CachedNetworkImageProvider(
          src,
          cacheManager: CoverCacheManager.instance,
        )
      : FileImage(
          File(src.startsWith('file://') ? Uri.parse(src).toFilePath() : src),
        );
  final stream = ResizeImage(
    base,
    width: 32,
    height: 32,
  ).resolve(ImageConfiguration.empty);
  final got = <ui.Image?>[];
  late final ImageStreamListener l;
  l = ImageStreamListener(
    (i, _) {
      if (got.isEmpty) got.add(i.image.clone());
    },
    onError: (_, _) {
      if (got.isEmpty) got.add(null);
    },
  );
  stream.addListener(l);
  while (got.isEmpty) {
    await Future<void>.delayed(const Duration(milliseconds: 8));
  }
  stream.removeListener(l);
  final img = got.first;
  if (img == null) return def;
  final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  final side = img.width;
  img.dispose();
  if (bd == null) return def;
  var neutralDark = 0, borderWhite = 0, borderN = 0, fullLumSum = 0.0;
  final fullN = side * side;
  for (var i = 0; i < fullN; i++) {
    final off = i * 4;
    final r = bd.getUint8(off) / 255.0,
        g = bd.getUint8(off + 1) / 255.0,
        b = bd.getUint8(off + 2) / 255.0;
    final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    final chr = math.max(r, math.max(g, b)) - math.min(r, math.min(g, b));
    fullLumSum += lum;
    if (lum < 0.09 && chr < 0.06) neutralDark++;
    final x = i % side, y = i ~/ side;
    if (x < 4 || x >= side - 4 || y < 4 || y >= side - 4) {
      borderN++;
      if (lum > 0.82) borderWhite++;
    }
  }
  final margin = (borderN > 0 && borderWhite / borderN > 0.22)
      ? (side * 0.14).floor()
      : 0;
  final areaBins = List<double>.filled(36, 0.0),
      br = List<double>.filled(36, 0.0),
      bg = List<double>.filled(36, 0.0),
      bb = List<double>.filled(36, 0.0);
  var mR = 0.0, mG = 0.0, mB = 0.0, lR = 0.0, lG = 0.0, lB = 0.0;
  var lumS = 0.0, lightCnt = 0, tintedCnt = 0, innerN = 0;
  for (var y = margin; y < side - margin; y++) {
    final yW = (y / side) < 0.72 ? 1.25 : 0.65;
    for (var x = margin; x < side - margin; x++) {
      final off = (y * side + x) * 4;
      final r = bd.getUint8(off) / 255.0,
          g = bd.getUint8(off + 1) / 255.0,
          b = bd.getUint8(off + 2) / 255.0;
      final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      final mx = math.max(r, math.max(g, b)),
          mn = math.min(r, math.min(g, b)),
          chr = mx - mn;
      lumS += lum;
      mR += r;
      mG += g;
      mB += b;
      innerN++;
      if (lum > 0.50) {
        lightCnt++;
        lR += r;
        lG += g;
        lB += b;
      }
      if (chr > 0.055 && lum > 0.025 && lum < 0.94) {
        tintedCnt++;
        final h = HSLColor.fromColor(
          Color.from(alpha: 1, red: r, green: g, blue: b),
        ).hue;
        final idx = (h ~/ 10) % 36;
        areaBins[idx] += yW;
        br[idx] += r * yW;
        bg[idx] += g * yW;
        bb[idx] += b * yW;
      }
    }
  }
  if (innerN == 0) innerN = 1;
  final avgLum = lumS / innerN,
      lightShare = lightCnt / innerN,
      colorShare = tintedCnt / innerN;
  var best = 0, bestArea = -1.0;
  for (var k = 0; k < 36; k++) {
    final win =
        areaBins[k] +
        0.85 * areaBins[(k + 1) % 36] +
        0.85 * areaBins[(k + 35) % 36] +
        0.45 * areaBins[(k + 2) % 36] +
        0.45 * areaBins[(k + 34) % 36];
    if (win > bestArea) {
      bestArea = win;
      best = k;
    }
  }
  var wSum = 0.0, cR = 0.0, cG = 0.0, cB = 0.0;
  for (var d = -2; d <= 2; d++) {
    final nb = (best + d + 36) % 36;
    wSum += areaBins[nb];
    cR += br[nb];
    cG += bg[nb];
    cB += bb[nb];
  }
  late final _AlbumPal res;
  if (colorShare < 0.16) {
    if (allowLight && (lightShare > 0.38 || avgLum > 0.45)) {
      final lTop = (0.83 + (avgLum - 0.44).clamp(0.0, 0.36) * 0.40).clamp(
        0.85,
        0.97,
      );
      res = (
        top: HSLColor.fromAHSL(1, 0, 0.0, lTop).toColor(),
        bot: HSLColor.fromAHSL(
          1,
          220,
          0.03,
          (lTop - 0.035).clamp(0.81, 0.94),
        ).toColor(),
        vibrant: const Color(0x8C000000),
        light: true,
      );
    } else {
      res = (
        top: const Color(0xFF181716),
        bot: const Color(0xFF111110),
        vibrant: const Color(0xA8FFFFFF),
        light: false,
      );
    }
  } else if (neutralDark / fullN > 0.36 && fullLumSum / fullN < 0.24) {
    res = (
      top: const Color(0xFF161616),
      bot: const Color(0xFF101010),
      vibrant: const Color(0xA8FFFFFF),
      light: false,
    );
  } else {
    final bgH = lightCnt > 0
        ? HSLColor.fromColor(
            Color.from(
              alpha: 1,
              red: lR / lightCnt,
              green: lG / lightCnt,
              blue: lB / lightCnt,
            ),
          )
        : const HSLColor.fromAHSL(1, 0, 0, 0);
    final domH = wSum > 0 ? HSLColor.fromColor(Color.from(alpha: 1, red: cR / wSum, green: cG / wSum, blue: cB / wSum)) : const HSLColor.fromAHSL(1, 0, 0, 0);
    final hasVibrant = colorShare >= 0.30 && domH.saturation >= 0.32;
    final isCoolOrMintPastel = !hasVibrant && bgH.hue >= 85 && bgH.hue <= 255 && bgH.saturation >= 0.07 && bgH.saturation < 0.22;
    if (false && allowLight && lightShare > 0.54 && isCoolOrMintPastel) {
      final sat = (bgH.saturation * 1.38).clamp(0.24, 0.48);
      final tl = bgH.lightness.clamp(0.75, 0.84);
      final topC = bgH.withSaturation(sat).withLightness(tl).toColor();
      final botC = bgH
          .withSaturation((sat * 0.92).clamp(0.18, 0.44))
          .withLightness((tl + 0.04).clamp(0.79, 0.88))
          .toColor();
      res = (
        top: topC,
        bot: botC,
        vibrant: Color.lerp(
          bgH.withSaturation(sat).withLightness(0.20).toColor(),
          Colors.black,
          0.38,
        )!.withValues(alpha: 0.74),
        light: true,
      );
    } else if (allowLight && lightShare > 0.68 && colorShare < 0.14 && bgH.saturation < 0.06) {
      final lTop = (0.85 + (avgLum - 0.45).clamp(0.0, 0.35) * 0.34).clamp(
        0.86,
        0.97,
      );
      res = (
        top: HSLColor.fromAHSL(1, 0, 0.0, lTop).toColor(),
        bot: HSLColor.fromAHSL(1, 0, 0.0, lTop - 0.035).toColor(),
        vibrant: const Color(0x8C000000),
        light: true,
      );
    } else if (allowLight && hasVibrant && avgLum > 0.40 && (domH.hue >= 34 && domH.hue <= 72)) {
      final sat = (domH.saturation * 0.72).clamp(0.42, 0.64);
      res = (
        top: domH.withSaturation(sat).withLightness(0.62).toColor(),
        bot: domH.withSaturation((sat * 0.92).clamp(0.36, 0.58)).withLightness(0.56).toColor(),
        vibrant: Colors.black.withValues(alpha: 0.62),
        light: true,
      );
    } else {
      res = _darkPalette(
        cR / wSum,
        cG / wSum,
        cB / wSum,
        mR / innerN,
        mG / innerN,
        mB / innerN,
        avgLum,
        colorShare,
        allowLight,
        neutralDark / fullN,
      );
    }
  }
  return _palCache[cacheKey] = res;
}

_AlbumPal _darkPalette(double fR, double fG, double fB, double aR, double aG, double aB, double avgLum, double colorShare, bool allowLight, double darkRatio) {
  final famH = HSLColor.fromColor(Color.from(alpha: 1, red: fR, green: fG, blue: fB));
  // Usar 94% del bin dominante puro para NO lavar el color con arena/blanco secundario!
  final blend = famH.saturation > 0.28 ? 0.95 : 0.82;
  var h = HSLColor.fromColor(Color.from(alpha: 1, red: fR * blend + aR * (1 - blend), green: fG * blend + aG * (1 - blend), blue: fB * blend + aB * (1 - blend)));

  // Mono real -> gris puro sin tinte celeste
  if (colorShare < 0.14 || h.saturation < 0.08) {
    return (top: const Color(0xFF181818), bot: const Color(0xFF101010), vibrant: const Color(0xA8FFFFFF), light: false);
  }

  final isGreen = h.hue >= 85 && h.hue < 166;
  final isTeal = h.hue >= 166 && h.hue < 194;
  final isCerulean = h.hue >= 194 && h.hue <= 242;
  final isRed = h.hue <= 38 || h.hue >= 330;
  final isVivid = famH.saturation >= 0.34 && colorShare >= 0.25;

  // Sin empujar Sparkling a violeta (+11 eliminado): mantiene el azul ceruleo puro de Apple Music (202°-210°)
  if (isCerulean && h.hue < 201) {
    h = h.withHue((h.hue + 4.0).clamp(201.0, 212.0));
  }

  // Saturacion rica y densa estilo Apple Music (cero aspecto lavado/lechoso)
  final sat = isGreen
      ? (h.saturation * 1.42).clamp(0.72, 0.88)
      : isTeal
      ? (h.saturation * 1.35).clamp(0.64, 0.84)
      : isCerulean
      ? (h.saturation * 1.45).clamp(0.70, 0.86)
      : isRed
      ? (h.saturation * 1.28).clamp(0.48, 0.74)
      : (isVivid ? (h.saturation * 1.38).clamp(0.58, 0.88) : (h.saturation * 1.25).clamp(0.32, 0.60));

  // Luminosidad profunda (evita que My Ballads o Sparkling se vean blancos/lavados)
  final baseL = isRed
      ? (allowLight ? 0.17 : (0.125 + avgLum * 0.025).clamp(0.12, 0.155))
      : isGreen
      ? (allowLight ? (0.195 + avgLum * 0.03).clamp(0.19, 0.23) : (0.145 + avgLum * 0.025).clamp(0.14, 0.175))
      : isTeal
      ? (allowLight ? (0.245 + avgLum * 0.035).clamp(0.24, 0.285) : (0.145 + avgLum * 0.025).clamp(0.14, 0.175))
      : isCerulean
      ? (allowLight ? (0.235 + avgLum * 0.035).clamp(0.23, 0.275) : (0.162 + avgLum * 0.025).clamp(0.155, 0.19))
      : (isVivid
            ? (allowLight ? (0.215 + avgLum * 0.035).clamp(0.21, 0.255) : (0.15 + avgLum * 0.03).clamp(0.145, 0.185))
            : (allowLight ? (0.165 + avgLum * 0.03).clamp(0.16, 0.20) : (0.118 + avgLum * 0.025).clamp(0.115, 0.148)));

  if (allowLight && avgLum > 0.56) {
    final tintLight = Color.lerp(
      const Color(0xFFFFFFFF),
      h.withSaturation((sat * 0.35).clamp(0.0, 0.30)).withLightness(0.95).toColor(),
      0.22,
    )!;
    return (
      top: const Color(0xFFFFFFFF),
      bot: tintLight,
      vibrant: Colors.black.withValues(alpha: 0.58),
      light: true,
    );
  }
  final topC = h.withSaturation(sat).withLightness(baseL).toColor();
  final botC = h
      .withSaturation((sat * 0.98).clamp(0.12, 0.90))
      .withLightness((baseL * (allowLight ? 0.72 : 0.56)).clamp(0.065, 0.22))
      .toColor();
  final vib = Color.lerp(h.withSaturation((sat * 0.76).clamp(0.20, 0.70)).withLightness(0.78).toColor(), Colors.white, 0.42)!.withValues(alpha: 0.84);
  return (top: topC, bot: botC, vibrant: vib, light: false);
}

class MornyeAppleAlbumSurface extends StatefulWidget {
  const MornyeAppleAlbumSurface({
    super.key,
    required this.imageSource,
    required this.scrollController,
    required this.child,
  });
  final String? imageSource;
  final ScrollController scrollController;
  final Widget child;
  @override
  State<MornyeAppleAlbumSurface> createState() =>
      _MornyeAppleAlbumSurfaceState();
}

class _MornyeAppleAlbumSurfaceState extends State<MornyeAppleAlbumSurface> {
  _AlbumPal _pal = (
    top: const Color(0xFF161616),
    bot: const Color(0xFF101010),
    vibrant: const Color(0xA8FFFFFF),
    light: false,
  );
  bool _hostLight = false;
  ModalRoute<dynamic>? _route;

  void _syncShellChrome(_AlbumPal p) {
    mornyeActiveAlbumTint.value = (color: p.bot, light: p.light);
    final r = _route ?? ModalRoute.of(context);
    if (r != null) {
      _route = r;
      ShellNavigationService.setChromeBrightness(
        owner: this,
        route: r,
        brightness: p.light ? Brightness.light : Brightness.dark,
        surface: p.bot,
      );
    }
  }

  @override
  void dispose() {
    mornyeActiveAlbumTint.value = null;
    ShellNavigationService.clearChromeBrightness(this);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    final hl = Theme.of(context).brightness == Brightness.light;
    if (hl != _hostLight || _pal.top == const Color(0xFF161616)) {
      _hostLight = hl;
      _resolve();
    } else {
      _syncShellChrome(_pal);
    }
  }

  @override
  void didUpdateWidget(covariant MornyeAppleAlbumSurface old) {
    super.didUpdateWidget(old);
    if (old.imageSource != widget.imageSource) {
      _resolve();
    }
  }

  void _resolve() {
    final src = widget.imageSource?.trim() ?? '';
    if (src.isEmpty) {
      return;
    }
    final key = '$src|$_hostLight';
    if (_palCache[key] case final hit?) {
      _pal = hit;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _syncShellChrome(hit);
        }
      });
      return;
    }
    _sampleCoverPalette(src, allowLight: _hostLight).then((p) {
      if (!mounted) {
        return;
      }
      setState(() => _pal = p);
      _syncShellChrome(p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final fg = _pal.light ? const Color(0xFF111113) : Colors.white;
    final br = _pal.light ? Brightness.light : Brightness.dark;
    final scheme = base.colorScheme.copyWith(
      brightness: br,
      surface: _pal.top,
      onSurface: fg,
      onSurfaceVariant: _pal.vibrant,
      primary: fg,
      onPrimary: _pal.light ? Colors.white : const Color(0xFF111113),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _pal.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: _pal.light
          ? SystemUiOverlayStyle.dark
          : SystemUiOverlayStyle.light,
      child: Theme(
        data: base.copyWith(
          brightness: br,
          scaffoldBackgroundColor: _pal.top,
          colorScheme: scheme,
          textTheme: base.textTheme.apply(bodyColor: fg, displayColor: fg),
          extensions: [for (final ext in base.extensions.values) if (ext is MornyeTheme) ext.copyWith(chromeSurface: _pal.top) else ext],
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_pal.top, _pal.bot],
            ),
          ),
          child: ScrollConfiguration(behavior: const _BouncingAlbumScrollBehavior(), child: widget.child),
        ),
      ),
      ),
    );
  }
}

class MornyeAppleScrollCover extends StatefulWidget {
  const MornyeAppleScrollCover({
    super.key,
    required this.size,
    required this.child,
  });
  final double size;
  final Widget child;
  @override
  State<MornyeAppleScrollCover> createState() => _MornyeAppleScrollCoverState();
}

class _MornyeAppleScrollCoverState extends State<MornyeAppleScrollCover> {
  final GlobalKey _capKey = GlobalKey();
  late Widget _sharp;
  ui.Image? _bakedBlur;
  bool _baking = false;

  @override
  void initState() {
    super.initState();
    _initSharp();
  }

  @override
  void didUpdateWidget(covariant MornyeAppleScrollCover old) {
    super.didUpdateWidget(old);
    if (old.child != widget.child || old.size != widget.size) {
      _bakedBlur?.dispose();
      _bakedBlur = null;
      _baking = false;
      _initSharp();
    }
  }

  @override
  void dispose() {
    _bakedBlur?.dispose();
    super.dispose();
  }

  void _initSharp() {
    _sharp = RepaintBoundary(
      key: _capKey,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.24),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(12), child: widget.child),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _bake());
  }

  Future<void> _bake() async {
    if (!mounted || _bakedBlur != null || _baking) return;
    final ro = _capKey.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary || ro.debugNeedsPaint) {
      Future<void>.delayed(const Duration(milliseconds: 60), _bake);
      return;
    }
    _baking = true;
    try {
      final raw = await ro.toImage(pixelRatio: (112.0 / widget.size).clamp(0.25, 1.0));
      final rec = ui.PictureRecorder();
      Canvas(rec).drawImageRect(
        raw,
        Rect.fromLTWH(0, 0, raw.width.toDouble(), raw.height.toDouble()),
        const Rect.fromLTWH(0, 0, 112, 112),
        Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 9.5, sigmaY: 9.5, tileMode: TileMode.decal),
      );
      final pic = rec.endRecording();
      final img = await pic.toImage(112, 112);
      pic.dispose();
      raw.dispose();
      if (!mounted) { img.dispose(); return; }
      setState(() => _bakedBlur = img);
    } catch (_) {
      _baking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pos = Scrollable.maybeOf(context)?.position;
    if (pos == null) return _sharp;
    return AnimatedBuilder(
      animation: pos,
      builder: (context, _) {
        final px = pos.hasContentDimensions ? pos.pixels : 0.0;
        if (px <= 0.5) {
          if (px < -0.5) {
            return Transform.scale(
              alignment: Alignment.topCenter,
              scale: 1.0 + (-px / 420.0).clamp(0.0, 0.14),
              child: _sharp,
            );
          }
          return _sharp;
        }
        if (_bakedBlur == null && !_baking) _bake();
        final t = (px / (widget.size * 1.12)).clamp(0.0, 1.0);
        if (t >= 0.995) return SizedBox.square(dimension: widget.size);
        final holdY = px * (0.64 * (1.0 - t * 0.45));
        final blurMix = ((t - 0.06) / 0.58).clamp(0.0, 1.0);
        final vis = (1.0 - Curves.easeIn.transform(((t - 0.30) / 0.70).clamp(0.0, 1.0))).clamp(0.0, 1.0);
        final sOp = ((1.0 - blurMix) * vis).clamp(0.0, 1.0);
        final bOp = (blurMix * vis).clamp(0.0, 1.0);
        return Transform.translate(
          offset: Offset(0, holdY),
          child: Transform.scale(
            scale: 1.0 + 0.10 * t,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (sOp > 0.01) sOp >= 0.995 ? _sharp : Opacity(opacity: sOp, child: _sharp),
                if (bOp > 0.01 && _bakedBlur != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: RawImage(
                      image: _bakedBlur,
                      width: widget.size,
                      height: widget.size,
                      fit: BoxFit.cover,
                      color: Colors.white.withValues(alpha: bOp),
                      colorBlendMode: BlendMode.modulate,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BouncingAlbumScrollBehavior extends ScrollBehavior {
  const _BouncingAlbumScrollBehavior();
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
