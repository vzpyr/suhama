abstract final class HtmlText {
  static final RegExp _brRegex = RegExp(r'<br\s*/?>', caseSensitive: false);
  static final RegExp _blockEndRegex = RegExp(
    r'</(p|div|li)>',
    caseSensitive: false,
  );
  static final RegExp _tagRegex = RegExp(r'<[^>]+>');
  static final RegExp _multiNewlineRegex = RegExp(r'\n{3,}');

  static String clean(String? input) {
    if (input == null || input.trim().isEmpty) {
      return '';
    }
    String text = input
        .replaceAll(_brRegex, '\n')
        .replaceAll(_blockEndRegex, '\n\n')
        .replaceAll(_tagRegex, '');
    text = text
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&#039;', "'")
        .replaceAll('&mdash;', '—')
        .replaceAll('&ndash;', '–')
        .replaceAll('&hellip;', '…')
        .replaceAll('&nbsp;', ' ');
    text = text.replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
      final int? code = int.tryParse(match.group(1) ?? '');
      return code == null ? match.group(0)! : String.fromCharCode(code);
    });
    text = text.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (match) {
      final int? code = int.tryParse(match.group(1) ?? '', radix: 16);
      return code == null ? match.group(0)! : String.fromCharCode(code);
    });
    return text.replaceAll(_multiNewlineRegex, '\n\n').trim();
  }
}
