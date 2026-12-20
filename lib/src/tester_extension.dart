import 'package:flutter/foundation.dart';
// Retain package:flutter/material.dart for Flutter >=3.24.0 compatibility without
// forcing a standalone material_ui dependency on apps not yet migrated to 3.50+.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'config.dart';
import 'coverage.dart';
import 'diagnosis.dart';
import 'fonts.dart';
import 'inspector.dart';
import 'targets.dart';

/// Convenience methods on [WidgetTester] for running headless multi-viewport overflow sweeps.
extension OverflowTesterExtension on WidgetTester {
  /// Sweeps [widget] across configured viewports, text scales, and expandable UI states,
  /// failing the test with a compact AI-ready culprit report if any layout violation occurs.
  ///
  /// Uses [OverflowTestConfig.defaults] for any omitted argument so apps can configure
  /// presets once in `test/flutter_test_config.dart`.
  ///
  /// ```dart
  /// testWidgets('Agenda screen fits mobile viewports', (tester) async {
  ///   await tester.testOverflows(const AgendaScreen());
  /// });
  /// ```
  Future<void> testOverflows(
    Widget widget, {
    LayoutTargets? targets,
    bool? failFast,
    bool? autoToggleExpandables,
    bool? loadMaterialFonts,
    bool? wrapWithMaterialApp,
    OverflowWidgetWrapper? wrapper,
    List<LayoutInteraction>? interactions,
    OverflowTestConfig? config,
  }) async {
    final OverflowTestConfig effective = _resolveConfig(
      base: config ?? OverflowTestConfig.defaults,
      targets: targets,
      failFast: failFast,
      autoToggleExpandables: autoToggleExpandables,
      loadMaterialFonts: loadMaterialFonts,
      wrapWithMaterialApp: wrapWithMaterialApp,
      wrapper: wrapper,
      interactions: interactions,
    );

    final OverflowSweepResult result = await runOverflowSweep(
      widget,
      config: effective,
    );

    if (result.hasViolations) {
      fail(result.formatFailureMessage(failFast: effective.failFast));
    }
  }

  /// Runs the same layout sweep as [testOverflows] and returns an [OverflowSweepResult]
  /// without calling [fail], useful for custom assertions or meta-testing.
  Future<OverflowSweepResult> runOverflowSweep(
    Widget widget, {
    OverflowTestConfig? config,
  }) async {
    final OverflowTestConfig effective = config ?? OverflowTestConfig.defaults;
    if (effective.loadMaterialFonts) {
      await runAsync(
        () => OverflowTestFonts.ensureLoaded(
          extraAliases: effective.fontFamilyAliases,
        ),
      );
    }

    final List<LayoutViolation> violations = <LayoutViolation>[];
    int checkedStates = 0;

    String activeViewport = '';
    double activeScale = 1.0;
    String activeInteraction = 'initial';
    bool frameHadPrimaryViolation = false;

    final FlutterExceptionHandler? originalOnError = FlutterError.onError;

    void customErrorHandler(FlutterErrorDetails details) {
      if (effective.failFast && violations.isNotEmpty) {
        return;
      }
      final LayoutViolation? violation = LayoutErrorInspector.inspect(
        details: details,
        viewportDescription: activeViewport,
        textScale: activeScale,
        interactionLabel: activeInteraction,
        hasPriorViolationInFrame: frameHadPrimaryViolation,
      );
      if (violation != null) {
        frameHadPrimaryViolation = true;
        violations.add(violation);
      }
    }

    try {
      FlutterError.onError = customErrorHandler;

      outerLoop:
      for (final ViewportTarget viewport in effective.targets.viewports) {
        view.physicalSize = viewport.physicalSize;
        view.devicePixelRatio = viewport.devicePixelRatio;

        for (final double scale in effective.targets.textScales) {
          platformDispatcher.textScaleFactorTestValue = scale;
          activeViewport = viewport.toString();
          activeScale = scale;
          activeInteraction = 'initial';
          frameHadPrimaryViolation = false;

          final Widget tree = KeyedSubtree(
            key: UniqueKey(),
            child: _wrapWidgetUnderTest(widget, effective),
          );

          await pumpWidget(tree);
          await _settleBounded(this, effective.settleTimeout);
          _drainPendingTestExceptions(this);
          OverflowTestCoverage.recordElementTree(binding.rootElement);
          checkedStates++;

          if (effective.failFast && violations.isNotEmpty) {
            break outerLoop;
          }

          if (effective.autoToggleExpandables) {
            final Finder tileFinder = _findExpansionTiles();
            final int tileCount = tileFinder.evaluate().length;
            for (int i = 0; i < tileCount; i++) {
              final Finder currentTiles = _findExpansionTiles();
              if (i >= currentTiles.evaluate().length) {
                break;
              }
              final Finder targetTile = currentTiles.at(i);
              final String tileTitle =
                  _extractExpansionTileLabel(targetTile, i);
              activeInteraction = 'after expanding $tileTitle';
              frameHadPrimaryViolation = false;

              await _tapExpansionTileHeader(this, targetTile);
              await _settleBounded(this, effective.settleTimeout);
              _drainPendingTestExceptions(this);
              OverflowTestCoverage.recordElementTree(binding.rootElement);
              checkedStates++;

              if (effective.failFast && violations.isNotEmpty) {
                break outerLoop;
              }

              // Collapse back so sibling tiles are tested cleanly too.
              activeInteraction = 'after collapsing $tileTitle';
              frameHadPrimaryViolation = false;
              await _tapExpansionTileHeader(this, targetTile);
              await _settleBounded(this, effective.settleTimeout);
              _drainPendingTestExceptions(this);
              OverflowTestCoverage.recordElementTree(binding.rootElement);
              checkedStates++;

              if (effective.failFast && violations.isNotEmpty) {
                break outerLoop;
              }
            }
          }

          for (final LayoutInteraction step in effective.interactions) {
            activeInteraction = step.label;
            frameHadPrimaryViolation = false;
            await step.run(this);
            await _settleBounded(this, effective.settleTimeout);
            _drainPendingTestExceptions(this);
            OverflowTestCoverage.recordElementTree(binding.rootElement);
            checkedStates++;

            if (effective.failFast && violations.isNotEmpty) {
              break outerLoop;
            }
          }
        }
      }

      // Unmount test widget cleanly before restoring viewport defaults while our error
      // handler is still active so teardown frames cannot leak unhandled errors.
      await pumpWidget(const SizedBox.shrink());
      _drainPendingTestExceptions(this);
    } finally {
      FlutterError.onError = originalOnError;
      _drainPendingTestExceptions(this);
      platformDispatcher.clearTextScaleFactorTestValue();
      view.resetPhysicalSize();
      view.resetDevicePixelRatio();
    }

    return OverflowSweepResult(
      checkedStatesCount: checkedStates,
      violations: violations,
    );
  }
}

OverflowTestConfig _resolveConfig({
  required OverflowTestConfig base,
  LayoutTargets? targets,
  bool? failFast,
  bool? autoToggleExpandables,
  bool? loadMaterialFonts,
  bool? wrapWithMaterialApp,
  OverflowWidgetWrapper? wrapper,
  List<LayoutInteraction>? interactions,
}) {
  return base.copyWith(
    targets: targets,
    failFast: failFast,
    autoToggleExpandables: autoToggleExpandables,
    loadMaterialFonts: loadMaterialFonts,
    wrapWithMaterialApp: wrapWithMaterialApp,
    wrapper: wrapper,
    interactions: interactions,
  );
}

Widget _wrapWidgetUnderTest(Widget child, OverflowTestConfig config) {
  final Widget wrapped =
      config.wrapper != null ? config.wrapper!(child) : child;
  if (!config.wrapWithMaterialApp || _isAppRoot(wrapped)) {
    return wrapped;
  }
  if (wrapped is Scaffold || _hasWidgetTypeName(wrapped, 'Scaffold')) {
    return MaterialApp(debugShowCheckedModeBanner: false, home: wrapped);
  }
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(body: wrapped),
  );
}

bool _isAppRoot(Widget widget) {
  return widget is WidgetsApp ||
      widget is MaterialApp ||
      widget is Directionality ||
      _hasWidgetTypeName(widget, 'MaterialApp');
}

bool _hasWidgetTypeName(Widget widget, String typeName) {
  final String raw = widget.runtimeType.toString();
  return raw == typeName || raw.startsWith('$typeName<');
}

Finder _findExpansionTiles() {
  return find.byWidgetPredicate(
    (Widget widget) =>
        widget is ExpansionTile || _hasWidgetTypeName(widget, 'ExpansionTile'),
    description: 'ExpansionTile',
  );
}

String _extractExpansionTileLabel(Finder tileFinder, int index) {
  final Finder textFinder = find.descendant(
    of: tileFinder,
    matching: find.byType(Text),
  );
  final Iterable<Element> elements = textFinder.evaluate();
  if (elements.isNotEmpty) {
    final Widget first = elements.first.widget;
    if (first is Text && (first.data?.trim().isNotEmpty ?? false)) {
      return 'ExpansionTile("${first.data!.trim()}")';
    }
  }
  return 'ExpansionTile #$index';
}

Future<void> _tapExpansionTileHeader(
  WidgetTester tester,
  Finder tileFinder,
) async {
  final Finder headerFinder = find.descendant(
    of: tileFinder,
    matching: find.byWidgetPredicate(
      (Widget widget) =>
          widget is ListTile || _hasWidgetTypeName(widget, 'ListTile'),
      description: 'ListTile',
    ),
  );
  final Finder tapTarget =
      headerFinder.evaluate().isNotEmpty ? headerFinder.first : tileFinder;
  try {
    await tester.ensureVisible(tapTarget);
  } on Object {
    // Ignore when not inside a scrollable container.
  }
  await tester.tap(tapTarget, warnIfMissed: false);
}

/// Pumps scheduled frames up to [timeout] without throwing if the UI has an infinite
/// animation (such as a `CircularProgressIndicator` or pulsing game board).
Future<void> _settleBounded(WidgetTester tester, Duration timeout) async {
  const Duration step = Duration(milliseconds: 50);
  Duration elapsed = Duration.zero;
  await tester.pump();
  while (tester.binding.hasScheduledFrame && elapsed < timeout) {
    await tester.pump(step);
    elapsed += step;
  }
}

void _drainPendingTestExceptions(WidgetTester tester) {
  while (tester.takeException() != null) {
    // Drained so TestWidgetsFlutterBinding does not append 100+ lines of raw dump.
  }
}
