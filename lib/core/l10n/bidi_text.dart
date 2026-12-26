import 'dart:ui' show TextDirection;

final RegExp _strongRtlRegex = RegExp(
  r'[\u0590-\u08FF\uFB1D-\uFDFD\uFE70-\uFEFC]',
);
final RegExp _strongLtrRegex = RegExp(r'[A-Za-z\u00C0-\u024F]');

/// Detects the paragraph base direction from the first strong BiDi character.
TextDirection detectStrongTextDirection(String text, TextDirection fallback) {
  final rtlMatch = _strongRtlRegex.firstMatch(text);
  final ltrMatch = _strongLtrRegex.firstMatch(text);
  if (rtlMatch == null && ltrMatch == null) {
    return fallback;
  }
  if (rtlMatch == null) {
    return TextDirection.ltr;
  }
  if (ltrMatch == null) {
    return TextDirection.rtl;
  }
  return rtlMatch.start < ltrMatch.start
      ? TextDirection.rtl
      : TextDirection.ltr;
}
