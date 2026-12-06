import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mornye/theme/app_tokens.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/widgets/app_icon.dart';
import 'package:mornye/widgets/app_icon_button.dart';
import 'package:mornye/utils/adaptive_layout.dart';
import 'package:mornye/utils/app_bar_layout.dart';

class AppHeaderCollapseScope extends InheritedNotifier<ValueNotifier<double>> {
  const AppHeaderCollapseScope({
    super.key,
    required ValueNotifier<double> super.notifier,
    required super.child,
  });

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppHeaderCollapseScope>()?.notifier?.value ?? 0.0;
}

class HeaderCollapsibleAction extends StatelessWidget {
  const HeaderCollapsibleAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final Widget icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final collapsed = AppHeaderCollapseScope.of(context) > 0.16;
    final fg = IconTheme.of(context).color ?? Theme.of(context).colorScheme.primary;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: collapsed ? 0.0 : 1.0),
      duration: const Duration(milliseconds: 520),
      curve: const Cubic(0.22, 1.20, 0.36, 1.0),
      builder: (context, val, _) {
        final wf = val.clamp(0.0, 1.15);
        final op = val.clamp(0.0, 1.0);
        final padH = (10.0 + 4.0 * val).clamp(9.0, 16.0);
        return Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: 44,
                maxWidth: wf <= 0.01 ? 44 : double.infinity,
                minHeight: 44,
                maxHeight: 44,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: wf <= 0.01 ? 0 : padH),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    icon,
                    if (wf > 0.005)
                      ClipRect(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          widthFactor: wf,
                          child: Opacity(
                            opacity: op,
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(start: 6),
                              child: Text(
                                label,
                                maxLines: 1,
                                style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class AppSliverHeader extends StatelessWidget {
  const AppSliverHeader.tabRoot({
    super.key,
    required this.title,
    this.actions,
    this.titleTrailing,
    this.alignToContent = false,
    this.contentInset,
  }) : leading = null,
       _showLeading = false;

  const AppSliverHeader.page({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.alignToContent = true,
  }) : contentInset = null,
       titleTrailing = null,
       _showLeading = true;

  final String title;
  final List<Widget>? actions;
  final Widget? titleTrailing;
  final Widget? leading;
  final bool alignToContent;
  final double? contentInset;
  final bool _showLeading;

  @override
  Widget build(BuildContext context) => _AppSliverHeaderHost(header: this);
}

class _AppSliverHeaderHost extends StatefulWidget {
  const _AppSliverHeaderHost({required this.header});
  final AppSliverHeader header;

  @override
  State<_AppSliverHeaderHost> createState() => _AppSliverHeaderHostState();
}

class _AppSliverHeaderHostState extends State<_AppSliverHeaderHost> {
  final ValueNotifier<double> _collapse = ValueNotifier<double>(0.0);

  static const double _leadingClearance = 56;
  static const double _contentMargin = 24;
  static const double _titleTrailingExtent = 56;

  @override
  void dispose() {
    _collapse.dispose();
    super.dispose();
  }

  static double _titleLineHeight(BuildContext context, String text, TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: text, style: Theme.of(context).textTheme.titleLarge!.merge(style)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout();
    final h = p.height;
    p.dispose();
    return h;
  }

  static bool _canGoBackInAnyNav(BuildContext context) {
    if (ModalRoute.of(context)?.canPop ?? false) return true;
    if (Navigator.maybeOf(context)?.canPop() ?? false) return true;
    return false;
  }

  Widget _albumMatchedBubble(ColorScheme cs, bool isDark, Widget child, {EdgeInsets margin = const EdgeInsets.symmetric(horizontal: 4), bool allowWide = false}) {
    return ValueListenableBuilder<double>(
      valueListenable: _collapse,
      builder: (context, t, w) {
        final targetB = t > 0.16 ? 1.0 : 0.0;
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(end: targetB),
          duration: const Duration(milliseconds: 480),
          curve: const Cubic(0.20, 1.24, 0.34, 1.0),
          child: w,
          builder: (context, rawB, innerW) {
            final b = rawB.clamp(0.0, 1.0);
            final springDx = rawB > 1.0
                ? (rawB - 1.0) * 34.0
                : (rawB < 0.0 ? rawB * 26.0 : 0.0);
            final springScale = 1.0 + (rawB - b) * 0.35;
            final baseFill = isDark
            ? Color.alphaBlend(cs.surfaceContainerHigh.withValues(alpha: 0.86), const Color(0xFF1C1C20))
            : Color.alphaBlend(cs.surfaceContainerHigh.withValues(alpha: 0.88), Colors.white);
        final stroke = isDark ? const Color(0x22FFFFFF) : const Color(0x16000000);
        final fg = Color.lerp(cs.primary, cs.onSurface, b)!;
        final baseTheme = Theme.of(context);
        final pill = AppHeaderCollapseScope(
          notifier: _collapse,
          child: Center(
            child: Container(
              margin: margin,
              constraints: BoxConstraints(
                minWidth: 44,
                maxWidth: allowWide ? double.infinity : 44,
                minHeight: 44,
                maxHeight: 44,
              ),
              decoration: BoxDecoration(
                color: baseFill.withValues(alpha: (isDark ? 0.88 : 0.94) * b),
                borderRadius: BorderRadius.circular(999),
                border: b > 0.05 ? Border.all(color: stroke.withValues(alpha: stroke.a * b), width: 0.7) : null,
                boxShadow: b > 0.08
                    ? [BoxShadow(color: Colors.black.withValues(alpha: (isDark ? 0.28 : 0.09) * b), blurRadius: 12, offset: const Offset(0, 3))]
                    : null,
              ),
              child: Theme(
                data: baseTheme.copyWith(
                  iconTheme: baseTheme.iconTheme.copyWith(color: fg, size: 24),
                  iconButtonTheme: IconButtonThemeData(
                    style: IconButton.styleFrom(
                      foregroundColor: fg,
                      iconSize: 24,
                      minimumSize: const Size.square(44),
                      maximumSize: const Size.square(44),
                      fixedSize: const Size.square(44),
                      padding: EdgeInsets.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ),
                child: innerW!,
              ),
            ),
          ),
        );
        return Transform.translate(
          offset: Offset(springDx, 0),
          child: Transform.scale(
            scale: springScale,
            child: pill,
          ),
        );
          },
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.header;
    final mornye = context.isMornye;
    final tokens = context.tokens;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = normalizedHeaderTopPadding(context);
    final showLeading = h._showLeading && (h.leading != null || _canGoBackInAnyNav(context));
    final sz = MediaQuery.sizeOf(context);
    final shortH = sz.height < sz.width && sz.height < 720 ? tokens.headerExpandedHeight - 24 : tokens.headerExpandedHeight;
    final expH = showLeading ? math.max(shortH, AppTokens.standard.headerExpandedHeight) : shortH;
    final maxH = expH + topPad;
    final edge = detailHeaderEdgeInset(context);

    final sysOverlay = (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
    );

    Widget? leadW;
    if (showLeading) {
      final raw = h.leading ??
          (mornye
              ? IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const Icon(Icons.chevron_left, size: 28),
                  onPressed: () => Navigator.maybePop(context),
                )
              : AppIconButton.filledTonal(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const AppIcon(Icons.arrow_back),
                  style: ButtonStyle(
                    backgroundColor: WidgetStatePropertyAll(cs.surfaceContainerHighest),
                    foregroundColor: WidgetStatePropertyAll(cs.onSurface),
                  ),
                  onPressed: () => Navigator.maybePop(context),
                ));
      leadW = Padding(
        padding: EdgeInsetsDirectional.only(start: edge),
        child: mornye ? _albumMatchedBubble(cs, isDark, raw, margin: EdgeInsets.zero) : raw,
      );
    }

    final acts = (mornye && h.actions != null)
        ? <Widget>[for (var i = 0; i < h.actions!.length; i++) _albumMatchedBubble(cs, isDark, h.actions![i], allowWide: !h._showLeading && i == h.actions!.length - 1)]
        : h.actions;

    return SliverAppBar(
      systemOverlayStyle: sysOverlay,
      expandedHeight: maxH,
      collapsedHeight: kToolbarHeight,
      floating: false,
      pinned: true,
      backgroundColor: mornye ? Colors.transparent : cs.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      automaticallyImplyLeading: false,
      leadingWidth: showLeading ? kToolbarHeight + edge : null,
      leading: leadW,
      actionsPadding: EdgeInsetsDirectional.only(end: edge),
      actions: acts,
      flexibleSpace: LayoutBuilder(
        builder: (context, constraints) {
          final st = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
          final minE = st?.minExtent ?? kToolbarHeight;
          final maxE = st?.maxExtent ?? maxH;
          final curE = st?.currentExtent ?? constraints.maxHeight;
          final delta = maxE - minE;
          final expandRatio = delta > 0 ? ((curE - minE) / delta).clamp(0.0, 1.0) : 0.0;
          final collapseT = 1.0 - expandRatio;
          if ((_collapse.value - collapseT).abs() > 0.01) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _collapse.value = collapseT;
            });
          }

          final offset = h.alignToContent ? h.contentInset ?? wideListInset(context) : 0.0;
          final margin = _contentMargin + offset;
          final trailIn = edge + offset;
          final leftPad = showLeading ? (_leadingClearance + edge) - (((_leadingClearance + edge) - margin) * expandRatio) : margin;
          final fSize = tokens.headerCollapsedTitleSize + (tokens.headerExpandedTitleSize - tokens.headerCollapsedTitleSize) * expandRatio;
          final titleOpacity = mornye ? ((expandRatio - 0.18) / 0.50).clamp(0.0, 1.0) : 1.0;
          final tStyle = TextStyle(
            fontSize: fSize,
            fontWeight: FontWeight.bold,
            letterSpacing: mornye ? -0.7 * expandRatio : null,
            color: cs.onSurface.withValues(alpha: titleOpacity),
          );

          final flex = FlexibleSpaceBar(
            centerTitle: false,
            expandedTitleScale: 1.0,
            titlePadding: EdgeInsetsDirectional.only(
              start: leftPad,
              end: h.titleTrailing == null ? tokens.gapLg : trailIn + _titleTrailingExtent + tokens.gapSm,
              bottom: tokens.gapLg,
            ),
            title: Semantics(
              header: true,
              child: Text(h.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: tStyle),
            ),
          );

          final bar = h.titleTrailing == null
              ? flex
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    flex,
                    PositionedDirectional(
                      end: trailIn,
                      bottom: tokens.gapLg + (_titleLineHeight(context, h.title, tStyle) - _titleTrailingExtent) / 2,
                      child: SizedBox.square(
                        dimension: _titleTrailingExtent,
                        child: Center(child: Opacity(opacity: titleOpacity, child: h.titleTrailing)),
                      ),
                    ),
                  ],
                );

          if (mornye) {
            return DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.65, 1.0],
                  colors: [
                    cs.surface.withValues(alpha: 0.68 * expandRatio + 0.22),
                    cs.surface.withValues(alpha: 0.60 * expandRatio),
                    cs.surface.withValues(alpha: 0.96 * expandRatio),
                  ],
                ),
              ),
              child: bar,
            );
          }

          return ColoredBox(
            color: Color.lerp(cs.surfaceContainer, cs.surface, expandRatio)!,
            child: bar,
          );
        },
      ),
    );
  }
}
