import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'targets.dart';

/// Custom interaction step executed inside each viewport and text-scale state.
class LayoutInteraction {
  /// Creates a named [run] callback exercised during a layout sweep.
  const LayoutInteraction({
    required this.label,
    required this.run,
  });

  /// Human-readable description included in failure reports (such as `'open filter sheet'`).
  final String label;

  /// Callback that performs taps, drags, or state transitions on the pumped widget tree.
  final Future<void> Function(WidgetTester tester) run;
}

/// Signature for wrapping a widget under test with app-level providers, themes, or scaffolds.
typedef OverflowWidgetWrapper = Widget Function(Widget child);

/// Configuration controlling how `testOverflows` sweeps viewports, fonts, and UI states.
///
/// Set [OverflowTestConfig.defaults] once inside `test/flutter_test_config.dart`
/// to share target sizes, themes, or provider wrappers across an entire test suite.
class OverflowTestConfig {
  /// Creates a configuration for `testOverflows`.
  const OverflowTestConfig({
    this.targets = LayoutTargets.mobilePortrait,
    this.failFast = true,
    this.autoToggleExpandables = true,
    this.loadMaterialFonts = true,
    this.fontFamilyAliases = const <String>[],
    this.wrapWithMaterialApp = true,
    this.wrapper,
    this.interactions = const <LayoutInteraction>[],
    this.settleTimeout = const Duration(seconds: 2),
  });

  /// Process-wide default configuration used when call-site parameters are omitted.
  ///
  /// Override this in `test/flutter_test_config.dart` so mobile-only or
  /// responsive web apps share one canonical viewport matrix everywhere.
  static OverflowTestConfig defaults = const OverflowTestConfig();

  /// Screen sizes and accessibility text scales exercised during the sweep.
  final LayoutTargets targets;

  /// Whether to abort immediately on the first detected layout violation.
  ///
  /// Defaults to `true` so AI coding loops (especially smaller/local models)
  /// fix one root constraint bug per fast `flutter test` cycle rather than
  /// chasing cascading downstream errors.
  final bool failFast;

  /// Whether to automatically tap discovered `ExpansionTile` widgets to test expanded states.
  final bool autoToggleExpandables;

  /// Whether to load proportional Roboto metrics from the Flutter SDK cache before pumping.
  ///
  /// Eliminates false-positive text overflows caused by `flutter test`'s square `Ahem` font.
  final bool loadMaterialFonts;

  /// Additional custom or `google_fonts` family names to alias to proportional Roboto metrics.
  final List<String> fontFamilyAliases;

  /// Whether bare widgets (not already rooted in a `WidgetsApp`) are wrapped in a `MaterialApp` + `Scaffold`.
  final bool wrapWithMaterialApp;

  /// Optional custom wrapper (such as `ProviderScope` or custom `Theme`) applied around the widget under test.
  final OverflowWidgetWrapper? wrapper;

  /// Additional interactive state transitions tested on every viewport/scale combination.
  final List<LayoutInteraction> interactions;

  /// Maximum duration spent pumping animations after initial mount or interactions.
  final Duration settleTimeout;

  /// Returns a copy of this configuration with selected fields overridden.
  OverflowTestConfig copyWith({
    LayoutTargets? targets,
    bool? failFast,
    bool? autoToggleExpandables,
    bool? loadMaterialFonts,
    List<String>? fontFamilyAliases,
    bool? wrapWithMaterialApp,
    OverflowWidgetWrapper? wrapper,
    List<LayoutInteraction>? interactions,
    Duration? settleTimeout,
  }) {
    return OverflowTestConfig(
      targets: targets ?? this.targets,
      failFast: failFast ?? this.failFast,
      autoToggleExpandables:
          autoToggleExpandables ?? this.autoToggleExpandables,
      loadMaterialFonts: loadMaterialFonts ?? this.loadMaterialFonts,
      fontFamilyAliases: fontFamilyAliases ?? this.fontFamilyAliases,
      wrapWithMaterialApp: wrapWithMaterialApp ?? this.wrapWithMaterialApp,
      wrapper: wrapper ?? this.wrapper,
      interactions: interactions ?? this.interactions,
      settleTimeout: settleTimeout ?? this.settleTimeout,
    );
  }
}
