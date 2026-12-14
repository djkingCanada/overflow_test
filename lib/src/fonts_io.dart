import 'dart:io';

import 'package:flutter/services.dart';

/// Attempts to load Roboto and MaterialIcons from the host Flutter SDK artifact cache,
/// registering proportional Roboto metrics under all requested [families].
Future<void> loadSdkMaterialFonts({
  required List<String> families,
  required bool loadIcons,
}) async {
  final Directory? fontsDir = _locateMaterialFontsDir();
  if (fontsDir == null || !fontsDir.existsSync()) {
    return;
  }

  final List<Uint8List> robotoBytes = <String>[
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Italic.ttf',
  ]
      .map((String name) =>
          File('${fontsDir.path}${Platform.pathSeparator}$name'))
      .where((File f) => f.existsSync())
      .map((File f) => f.readAsBytesSync())
      .toList();

  if (robotoBytes.isNotEmpty) {
    for (final String family in families) {
      final FontLoader loader = FontLoader(family);
      for (final Uint8List bytes in robotoBytes) {
        loader.addFont(
          Future<ByteData>.value(ByteData.sublistView(bytes)),
        );
      }
      await loader.load();
    }
  }

  if (loadIcons) {
    final File iconsFile = File(
      '${fontsDir.path}${Platform.pathSeparator}MaterialIcons-Regular.otf',
    );
    if (iconsFile.existsSync()) {
      final Uint8List bytes = iconsFile.readAsBytesSync();
      final FontLoader iconLoader = FontLoader('MaterialIcons')
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await iconLoader.load();
    }
  }
}

Directory? _locateMaterialFontsDir() {
  final String sep = Platform.pathSeparator;
  final String? envRoot = Platform.environment['FLUTTER_ROOT'];
  if (envRoot != null && envRoot.isNotEmpty) {
    final Directory candidate = Directory(
      '$envRoot${sep}bin${sep}cache${sep}artifacts${sep}material_fonts',
    );
    if (candidate.existsSync()) {
      return candidate;
    }
  }

  // Walk upward from `<flutter>/bin/cache/dart-sdk/bin/dart` (or `flutter_tester`).
  Directory dir = File(Platform.resolvedExecutable).parent;
  for (int i = 0; i < 8; i++) {
    final Directory directCache = Directory(
      '${dir.path}${sep}bin${sep}cache${sep}artifacts${sep}material_fonts',
    );
    if (directCache.existsSync()) {
      return directCache;
    }
    final Directory nestedCache = Directory(
      '${dir.path}${sep}cache${sep}artifacts${sep}material_fonts',
    );
    if (nestedCache.existsSync()) {
      return nestedCache;
    }
    final Directory parent = dir.parent;
    if (parent.path == dir.path) {
      break;
    }
    dir = parent;
  }
  return null;
}
