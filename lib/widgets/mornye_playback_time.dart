import 'package:material_ui/material_ui.dart';

class MornyePlaybackTime extends StatelessWidget {
  const MornyePlaybackTime({
    super.key,
    required this.seconds,
    this.remaining = false,
    this.style,
    this.textAlign = TextAlign.start,
  });

  final int seconds;
  final bool remaining;
  final TextStyle? style;
  final TextAlign textAlign;

  String _format(int totalSeconds) {
    final s = totalSeconds.abs();
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = (s % 60).toString().padLeft(2, '0');
    final prefix = remaining ? '-' : '';
    if (h > 0) {
      return '$prefix$h:${m.toString().padLeft(2, '0')}:$sec';
    }
    return '$prefix$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _format(seconds),
      maxLines: 1,
      softWrap: false,
      textAlign: textAlign,
      style: (style ?? const TextStyle()).copyWith(
        fontSize: 12.0,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        foreground: Paint()..color = const Color(0x6CFFFFFF)..blendMode = BlendMode.plus,
      ),
    );
  }
}
