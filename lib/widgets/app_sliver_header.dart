import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:mornye/theme/app_tokens.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/widgets/app_icon.dart';
import 'package:mornye/widgets/app_icon_button.dart';
import 'package:mornye/utils/adaptive_layout.dart';
import 'package:mornye/utils/app_bar_layout.dart';

final Expando<ValueNotifier<double>> _collapseBus = Expando<ValueNotifier<double>>();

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

  static const double _leadingClearance = 56;
  static const double _contentMargin = 24;
  static const double _titleTrailingExtent = 56;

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

  static bool _isNestedNavigatorRoot(BuildContext context) {
    if (ModalRoute.of(context)?.canPop ?? true) return false;
    final nav = Navigator.maybeOf(context);
    return nav != null && !identical(nav, Navigator.maybeOf(context, rootNavigator: true));
  }

  Widget _oneUiBubble(ValueNotifier<double> bus, bool isDark, Widget child, {EdgeInsets margin = const EdgeInsets.symmetric(horizontal: 3, vertical: 6)}) {
    return ValueListenableBuilder<double>(
      valueListenable: bus,
      builder: (context, t, w) {
        final b = ((t - 0.15) / 0.45).clamp(0.0, 1.0);
        final fill = isDark ? const Color(0xE6252529) : const Color(0xEDFFFFFF);
        final stroke = isDark ? const Color(0x22FFFFFF) : const Color(0x14000000);
        return Container(
          margin: margin,
          decoration: BoxDecoration(
            color: fill.withValues(alpha: fill.a * b),
            borderRadius: BorderRadius.circular(999),
            border: b > 0.05 ? Border.all(color: stroke.withValues(alpha: stroke.a * b), width: 0.7) : null,
            boxShadow: b > 0.08
                ? [BoxShadow(color: Colors.black.withValues(alpha: (isDark ? 0.24 : 0.08) * b), blurRadius: 12, offset: const Offset(0, 3))]
                : null,
          ),
          child: w,
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final mornye = context.isMornye;
    final tokens = context.tokens;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = normalizedHeaderTopPadding(context);
    final showLeading = _showLeading && (leading != null || !_isNestedNavigatorRoot(context));
    final sz = MediaQuery.sizeOf(context);
    final shortH = sz.height < sz.width && sz.height < 720 ? tokens.headerExpandedHeight - 24 : tokens.headerExpandedHeight;
    final expH = showLeading ? math.max(shortH, AppTokens.standard.headerExpandedHeight) : shortH;
    final maxH = expH + topPad;
    final edge = detailHeaderEdgeInset(context);
    final bus = _collapseBus[this] ??= ValueNotifier<double>(0.0);

    Widget? leadW;
    if (showLeading) {
      final raw = leading ??
          (mornye
              ? AppIconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const AppIcon(Icons.chevron_left),
                  onPressed: () => Navigator.pop(context),
                )
              : AppIconButton.filledTonal(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const AppIcon(Icons.arrow_back),
                  onPressed: () => Navigator.pop(context),
                ));
      leadW = Padding(
        padding: EdgeInsetsDirectional.only(start: edge),
        child: mornye ? _oneUiBubble(bus, isDark, raw, margin: const EdgeInsets.symmetric(vertical: 6)) : raw,
      );
    }

    final acts = (mornye && actions != null)
        ? <Widget>[for (final a in actions!) _oneUiBubble(bus, isDark, a)]
        : actions;

    return SliverAppBar(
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
          if ((bus.value - collapseT).abs() > 0.01) {
            WidgetsBinding.instance.addPostFrameCallback((_) => bus.value = collapseT);
          }

          final offset = alignToContent ? contentInset ?? wideListInset(context) : 0.0;
          final margin = _contentMargin + offset;
          final trailIn = edge + offset;
          final leftPad = showLeading ? (_leadingClearance + edge) - (((_leadingClearance + edge) - margin) * expandRatio) : margin;
          final fSize = tokens.headerCollapsedTitleSize + (tokens.headerExpandedTitleSize - tokens.headerCollapsedTitleSize) * expandRatio;
          final titleOpacity = mornye ? ((expandRatio - 0.18) / 0.52).clamp(0.0, 1.0) : 1.0;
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
              end: titleTrailing == null ? tokens.gapLg : trailIn + _titleTrailingExtent + tokens.gapSm,
              bottom: tokens.gapLg,
            ),
            title: Semantics(
              header: true,
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: tStyle),
            ),
          );

          final bar = titleTrailing == null
              ? flex
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    flex,
                    PositionedDirectional(
                      end: trailIn,
                      bottom: tokens.gapLg + (_titleLineHeight(context, title, tStyle) - _titleTrailingExtent) / 2,
                      child: SizedBox.square(
                        dimension: _titleTrailingExtent,
                        child: Center(child: Opacity(opacity: titleOpacity, child: titleTrailing)),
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
                    cs.surface.withValues(alpha: 0.72 * expandRatio + 0.18),
                    cs.surface.withValues(alpha: 0.75 * expandRatio),
                    cs.surface.withValues(alpha: 0.95 * expandRatio),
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
