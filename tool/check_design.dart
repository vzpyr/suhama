import 'dart:io';

const String tokenPath = 'lib/theme/tsuzuri_tokens.dart';

const Set<String> typographyRendererFiles = {
  'lib/players/image/image_page_model.dart',
  'lib/players/video/video_player_screen.dart',
};

final RegExp rawColor = RegExp(r'\bColor\(0x');
final RegExp bareColor = RegExp(r'(?<![\w.])Colors\.(?!transparent\b)');
final RegExp rawRadius = RegExp(
  r'(?:\bBorderRadius|\bRadius|\.Radius)\.circular\(',
);
final RegExp rawCurve = RegExp(r'\bCurves\.');
final RegExp rawDuration = RegExp(
  r'\bDuration\(\s*(?:milliseconds|seconds):\s*\d',
);
final RegExp rawTextStyle = RegExp(r'(?<![.\w])TextStyle\(');
final RegExp rawFontSize = RegExp(r'fontSize:\s*\d');
final RegExp stringLiteral = RegExp(r'''(['"])((?:\\.|(?!\1).)*)\1''');

void main() {
  final Directory root = Directory.current;
  final List<String> violations = [];
  final List<File> files = Directory('${root.path}/lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .toList();

  for (final File file in files) {
    final String path = file.path
        .substring(root.path.length + 1)
        .replaceAll(r'\', '/');
    if (path == tokenPath) {
      continue;
    }
    final bool isUi =
        path == 'lib/app.dart' ||
        path.startsWith('lib/widgets/') ||
        path.startsWith('lib/screens/') ||
        path.startsWith('lib/players/') ||
        path.startsWith('lib/library/') ||
        path.startsWith('lib/theme/app_theme.dart');
    final bool isStringChecked =
        path.startsWith('lib/screens/') ||
        path.startsWith('lib/widgets/') ||
        path.startsWith('lib/library/') ||
        path.startsWith('lib/players/') ||
        path.startsWith('lib/theme/app_theme.dart') ||
        path == 'lib/core/enums.dart';
    final List<String> lines = file.readAsLinesSync();
    for (int index = 0; index < lines.length; index++) {
      final String line = lines[index];
      final String trimmed = line.trim();
      final int number = index + 1;
      void flag(String rule) {
        violations.add('$path:$number: $rule: $trimmed');
      }

      if (isStringChecked &&
          !trimmed.startsWith('//') &&
          !line.contains('RegExp') &&
          !line.contains('replaceAll')) {
        for (final RegExpMatch match in stringLiteral.allMatches(line)) {
          final String literal = (match.group(2) ?? '').replaceAll(
            RegExp(r'\$\{[^}]*\}'),
            '',
          );
          if (literal.contains(' & ')) {
            flag('ampersand in UI string');
          }
          if (literal.contains('!')) {
            flag('exclamation mark in UI string');
          }
          if (literal.contains('...') || literal.contains('…')) {
            flag('ellipsis in UI string');
          }
        }
      }

      if (rawColor.hasMatch(line)) {
        flag('raw Color');
      }
      if (bareColor.hasMatch(line)) {
        flag('bare Colors.*');
      }
      if (rawRadius.hasMatch(line)) {
        flag('raw radius');
      }
      if (rawCurve.hasMatch(line)) {
        flag('raw curve');
      }
      if (isUi && rawDuration.hasMatch(line) && !line.contains('Timer(')) {
        flag('raw animation duration');
      }
      if (!typographyRendererFiles.contains(path)) {
        if (rawTextStyle.hasMatch(line) &&
            !line.contains('const TextStyle()')) {
          flag('raw TextStyle');
        }
        if (rawFontSize.hasMatch(line)) {
          flag('raw fontSize');
        }
      }
    }
  }

  if (violations.isEmpty) {
    stdout.writeln('Design check passed');
    return;
  }
  for (final String violation in violations) {
    stdout.writeln(violation);
  }
  stdout.writeln('${violations.length} design violation(s)');
  exitCode = 1;
}
