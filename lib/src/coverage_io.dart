import 'dart:io';

import 'coverage_scanner.dart';

/// Reads all `.dart` files under [libDir] into a map of `{relativePath: source}`.
Map<String, String> readDartSourcesInDirectory(String libDir) {
  final Directory root = Directory(libDir);
  if (!root.existsSync()) {
    return const <String, String>{};
  }

  final String normalizedBase = WidgetCoverageScanner.normalizePath(libDir);
  final String trimmedBase = normalizedBase.endsWith('/')
      ? normalizedBase.substring(0, normalizedBase.length - 1)
      : normalizedBase;
  final String rootAbs =
      WidgetCoverageScanner.normalizePath(root.absolute.path);
  final String rootPrefix = rootAbs.endsWith('/') ? rootAbs : '$rootAbs/';

  final Map<String, String> result = <String, String>{};
  for (final FileSystemEntity entity
      in root.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) {
      continue;
    }
    final String absPath =
        WidgetCoverageScanner.normalizePath(entity.absolute.path);
    if (!absPath.endsWith('.dart')) {
      continue;
    }
    final String relInside = absPath.startsWith(rootPrefix)
        ? absPath.substring(rootPrefix.length)
        : absPath;
    final String relativePath = trimmedBase.isEmpty || trimmedBase == '.'
        ? relInside
        : '$trimmedBase/$relInside';
    try {
      result[relativePath] = entity.readAsStringSync();
    } on FileSystemException {
      // Skip unreadable files rather than crashing the whole coverage pass.
    }
  }
  return result;
}
