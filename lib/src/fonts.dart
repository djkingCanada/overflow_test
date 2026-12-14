import 'fonts_stub.dart' if (dart.library.io) 'fonts_io.dart' as impl;

/// Loads proportional Roboto and Material icon fonts from the local Flutter SDK cache.
///
/// Running `flutter test` defaults to the blocky `Ahem` square glyph font, where every
/// character is `1em` wide and triggers false-positive horizontal text overflows.
/// Loading Roboto once per test process (and aliasing common `google_fonts` and system
/// fallback families) gives realistic text metrics with zero bundled binary assets.
class OverflowTestFonts {
  OverflowTestFonts._();

  static final Set<String> _loadedFamilies = <String>{};
  static bool _baseLoaded = false;

  /// Default font family aliases backed by proportional Roboto metrics in `flutter test`,
  /// covering standard system fallbacks and widely used `google_fonts` families.
  static const List<String> defaultAliases = <String>[
    'Roboto',
    'sans-serif',
    '.AppleSystemUIFont',
    'SF Pro Text',
    'SF Pro Display',
    'Helvetica Neue',
    'Segoe UI',
    'Outfit',
    'Outfit_regular',
    'Outfit_500',
    'Outfit_600',
    'Outfit_700',
    'Inter',
    'Inter_regular',
    'Inter_500',
    'Inter_600',
    'Inter_700',
    'Poppins',
    'Poppins_regular',
    'PlusJakartaSans',
    'PlusJakartaSans_regular',
    'Lato',
    'Lato_regular',
  ];

  /// Loads cached Material fonts and registers [extraAliases] once per test process.
  static Future<void> ensureLoaded({
    List<String> extraAliases = const <String>[],
  }) async {
    final List<String> toRegister = <String>[
      if (!_baseLoaded) ...defaultAliases,
      ...extraAliases,
    ].where((String f) => !_loadedFamilies.contains(f)).toList();

    if (_baseLoaded && toRegister.isEmpty) {
      return;
    }
    final bool includeIcons = !_baseLoaded;
    _baseLoaded = true;
    _loadedFamilies.addAll(toRegister);
    await impl.loadSdkMaterialFonts(
      families: toRegister,
      loadIcons: includeIcons,
    );
  }
}
