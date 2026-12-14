import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'coverage_scanner.dart';
import 'coverage_stub.dart' if (dart.library.io) 'coverage_io.dart' as io;
import 'diagnosis.dart';
import 'inspector.dart';

/// Configuration controlling which `lib/` widgets must be covered by overflow tests
/// and which widgets or paths are explicitly overridden.
class OverflowCoverageConfig {
  /// Creates a coverage verification configuration.
  const OverflowCoverageConfig({
    this.libDir = 'lib',
    this.ignoreWidgets = const <String>{},
    this.ignorePaths = const <String>[],
    this.includePrivateWidgets = true,
    this.extraWidgetBaseClasses = const <String>{},
  });

  /// Process-wide default coverage configuration.
  ///
  /// Override this once in `test/flutter_test_config.dart` to share ignored
  /// widgets and paths across your suite.
  static OverflowCoverageConfig defaults = const OverflowCoverageConfig();

  /// Root directory scanned for concrete Flutter `Widget` declarations.
  final String libDir;

  /// Widget class names (such as `'MyApp'`) or file-qualified private names
  /// (such as `'lib/ui/home.dart::_DebugRibbon'`) exempted from coverage checks.
  final Set<String> ignoreWidgets;

  /// Glob patterns for Dart files exempted from coverage checks
  /// (for example, `['lib/generated/**', '**/*.g.dart']`).
  final List<String> ignorePaths;

  /// Whether library-private widgets (`_FooWidget`) are included in coverage checks.
  ///
  /// Defaults to `true` so untested private states (such as `_ErrorBanner` or
  /// `_ConfirmDialog`) are caught while mounted private helpers pass automatically.
  final bool includePrivateWidgets;

  /// Additional superclass names from third-party packages treated as widget bases.
  final Set<String> extraWidgetBaseClasses;

  /// Returns a copy of this configuration with selected fields overridden.
  OverflowCoverageConfig copyWith({
    String? libDir,
    Set<String>? ignoreWidgets,
    List<String>? ignorePaths,
    bool? includePrivateWidgets,
    Set<String>? extraWidgetBaseClasses,
  }) {
    return OverflowCoverageConfig(
      libDir: libDir ?? this.libDir,
      ignoreWidgets: ignoreWidgets ?? this.ignoreWidgets,
      ignorePaths: ignorePaths ?? this.ignorePaths,
      includePrivateWidgets:
          includePrivateWidgets ?? this.includePrivateWidgets,
      extraWidgetBaseClasses:
          extraWidgetBaseClasses ?? this.extraWidgetBaseClasses,
    );
  }
}

/// Snapshot comparing all discovered concrete widgets in `lib/` against widgets
/// actually mounted during `testOverflows` / `runOverflowSweep` runs.
class OverflowCoverageReport {
  /// Creates a coverage report from partitioned widget lists.
  const OverflowCoverageReport({
    required this.libDir,
    required this.allWidgets,
    required this.coveredWidgets,
    required this.ignoredWidgets,
    required this.uncoveredWidgets,
  });

  /// Directory that was scanned (typically `'lib'`).
  final String libDir;

  /// All discovered concrete widgets (after `ignorePaths` and `includePrivateWidgets`).
  final List<WidgetDeclaration> allWidgets;

  /// Widgets that were mounted during at least one overflow sweep.
  final List<WidgetDeclaration> coveredWidgets;

  /// Widgets explicitly overridden via `// overflow_test: ignore`,
  /// `// overflow_test: ignore_file`, or `ignoreWidgets`.
  final List<WidgetDeclaration> ignoredWidgets;

  /// Widgets that were neither mounted during an overflow sweep nor overridden.
  final List<WidgetDeclaration> uncoveredWidgets;

  /// Whether any non-overridden widget failed to be covered.
  bool get hasUncovered => uncoveredWidgets.isNotEmpty;

  /// Formats a compact, actionable failure report optimized for AI dev loops.
  String formatFailureMessage() {
    if (uncoveredWidgets.isEmpty) {
      return '';
    }
    final StringBuffer buffer = StringBuffer();
    final String overrideSuffix =
        ignoredWidgets.isEmpty ? '' : ' (${ignoredWidgets.length} overridden)';
    buffer.writeln(
      'OverflowCoverageFailure: ${uncoveredWidgets.length} of ${allWidgets.length} '
      'widget(s) in $libDir/ were not covered during overflow tests$overrideSuffix:',
    );
    for (final WidgetDeclaration widget in uncoveredWidgets) {
      buffer.writeln('  - ${widget.name} (${widget.shortCoordinate})');
    }
    buffer.writeln(
      'Fix: Add a tester.testOverflows(...) test (or LayoutInteraction) that mounts each widget, '
      'or override with `// overflow_test: ignore` above the class, `// overflow_test: ignore_file` '
      'at the top of the file, or `ignoreWidgets` / `ignorePaths` in OverflowCoverageConfig.',
    );
    return buffer.toString().trimRight();
  }
}

/// Tracks widgets mounted during `testOverflows` / `runOverflowSweep` runs and
/// verifies that every concrete widget in `lib/` was exercised or overridden.
class OverflowTestCoverage {
  OverflowTestCoverage._();

  static final Set<Type> _seenTypes = <Type>{};
  static final Set<String> _coveredPublicNames = <String>{};
  static final Set<String> _coveredPrivateByFile = <String>{};
  static final Set<String> _coveredPrivateFallbackNames = <String>{};

  /// Clears all recorded runtime widget coverage for the current test isolate.
  static void reset() {
    _seenTypes.clear();
    _coveredPublicNames.clear();
    _coveredPrivateByFile.clear();
    _coveredPrivateFallbackNames.clear();
  }

  /// Unmodifiable view of public widget class names recorded so far.
  static Set<String> get coveredPublicWidgetNames =>
      Set<String>.unmodifiable(_coveredPublicNames);

  /// Unmodifiable view of file-qualified private widgets (`'lib/foo.dart::_Bar'`) recorded so far.
  static Set<String> get coveredPrivateWidgets =>
      Set<String>.unmodifiable(_coveredPrivateByFile);

  /// Manually records a widget class as covered (primarily for custom harnesses or unit tests).
  static void recordMountedWidget({
    required String typeName,
    String? sourceFile,
  }) {
    final String cleanName = stripTypeArguments(typeName);
    if (cleanName.isEmpty) {
      return;
    }
    if (cleanName.startsWith('_')) {
      _coveredPrivateFallbackNames.add(cleanName);
      if (sourceFile != null && sourceFile.isNotEmpty) {
        final String normalized =
            WidgetCoverageScanner.normalizePath(sourceFile);
        _coveredPrivateByFile.add('$normalized::$cleanName');
      }
    } else {
      _coveredPublicNames.add(cleanName);
    }
  }

  /// Walks the mounted [Element] tree rooted at [rootElement] and records every
  /// mounted widget type, resolving source file paths once per private widget `Type`.
  static void recordElementTree(Element? rootElement) {
    if (rootElement == null) {
      return;
    }
    void visit(Element element) {
      final Widget widget = element.widget;
      final Type runtimeType = widget.runtimeType;
      if (_seenTypes.add(runtimeType)) {
        final String cleanName = stripTypeArguments(runtimeType.toString());
        if (cleanName.startsWith('_')) {
          _coveredPrivateFallbackNames.add(cleanName);
          final SourceLocation? loc =
              LayoutErrorInspector.extractLocation(element);
          if (loc != null && loc.file.isNotEmpty) {
            final String normalized =
                WidgetCoverageScanner.normalizePath(loc.file);
            _coveredPrivateByFile.add('$normalized::$cleanName');
          }
        } else if (cleanName.isNotEmpty) {
          _coveredPublicNames.add(cleanName);
        }
      }
      element.visitChildren(visit);
    }

    visit(rootElement);
  }

  /// Scans `lib/` and compares discovered concrete widgets against recorded runtime
  /// coverage, returning an [OverflowCoverageReport] without throwing.
  ///
  /// Pass [sourceFilesOverride] to analyze an in-memory map of `{path: dartSource}`
  /// instead of reading from disk (useful for unit testing).
  static OverflowCoverageReport analyze({
    OverflowCoverageConfig? config,
    String? libDir,
    Set<String>? ignoreWidgets,
    List<String>? ignorePaths,
    bool? includePrivateWidgets,
    Set<String>? extraWidgetBaseClasses,
    Map<String, String>? sourceFilesOverride,
  }) {
    final OverflowCoverageConfig effective =
        (config ?? OverflowCoverageConfig.defaults).copyWith(
      libDir: libDir,
      ignoreWidgets: ignoreWidgets,
      ignorePaths: ignorePaths,
      includePrivateWidgets: includePrivateWidgets,
      extraWidgetBaseClasses: extraWidgetBaseClasses,
    );

    final Map<String, String> files =
        sourceFilesOverride ?? io.readDartSourcesInDirectory(effective.libDir);

    final List<WidgetDeclaration> allWidgets =
        WidgetCoverageScanner.scanSources(
      files,
      includePrivateWidgets: effective.includePrivateWidgets,
      ignorePaths: effective.ignorePaths,
      extraWidgetBaseClasses: effective.extraWidgetBaseClasses,
    );

    // Count occurrences of each private widget name so fallback matching (when
    // --no-track-widget-creation is active) only applies to unambiguous names.
    final Map<String, int> privateNameCounts = <String, int>{};
    for (final WidgetDeclaration w in allWidgets) {
      if (w.isPrivate) {
        privateNameCounts[w.name] = (privateNameCounts[w.name] ?? 0) + 1;
      }
    }

    final List<WidgetDeclaration> covered = <WidgetDeclaration>[];
    final List<WidgetDeclaration> ignored = <WidgetDeclaration>[];
    final List<WidgetDeclaration> uncovered = <WidgetDeclaration>[];

    for (final WidgetDeclaration widget in allWidgets) {
      final bool isCovered = _isWidgetCovered(
        widget,
        isUniquePrivateName: (privateNameCounts[widget.name] ?? 0) == 1,
      );
      if (isCovered) {
        covered.add(widget);
        continue;
      }

      final bool isOverridden = widget.isIgnoredByComment ||
          effective.ignoreWidgets.contains(widget.name) ||
          effective.ignoreWidgets.contains(widget.qualifiedKey);
      if (isOverridden) {
        ignored.add(widget);
        continue;
      }

      uncovered.add(widget);
    }

    return OverflowCoverageReport(
      libDir: WidgetCoverageScanner.normalizePath(effective.libDir),
      allWidgets: List<WidgetDeclaration>.unmodifiable(allWidgets),
      coveredWidgets: List<WidgetDeclaration>.unmodifiable(covered),
      ignoredWidgets: List<WidgetDeclaration>.unmodifiable(ignored),
      uncoveredWidgets: List<WidgetDeclaration>.unmodifiable(uncovered),
    );
  }

  /// Verifies that every concrete widget in `lib/` was covered during overflow
  /// tests (unless overridden), calling [fail] with an AI-ready report otherwise.
  static OverflowCoverageReport verify({
    OverflowCoverageConfig? config,
    String? libDir,
    Set<String>? ignoreWidgets,
    List<String>? ignorePaths,
    bool? includePrivateWidgets,
    Set<String>? extraWidgetBaseClasses,
    Map<String, String>? sourceFilesOverride,
  }) {
    final OverflowCoverageReport report = analyze(
      config: config,
      libDir: libDir,
      ignoreWidgets: ignoreWidgets,
      ignorePaths: ignorePaths,
      includePrivateWidgets: includePrivateWidgets,
      extraWidgetBaseClasses: extraWidgetBaseClasses,
      sourceFilesOverride: sourceFilesOverride,
    );
    if (report.hasUncovered) {
      fail(report.formatFailureMessage());
    }
    return report;
  }

  static bool _isWidgetCovered(
    WidgetDeclaration widget, {
    required bool isUniquePrivateName,
  }) {
    if (!widget.isPrivate) {
      return _coveredPublicNames.contains(widget.name);
    }
    // Check exact file match and any sibling files in the same Dart library (`part` files).
    for (final String libFile in widget.libraryFiles) {
      if (_coveredPrivateByFile.contains('$libFile::${widget.name}')) {
        return true;
      }
    }
    if (_coveredPrivateByFile.contains(widget.qualifiedKey)) {
      return true;
    }
    // Fallback when widget-creation tracking is disabled and the private name is unique.
    if (isUniquePrivateName &&
        !_hasAnyFileQualifiedRecord(widget.name) &&
        _coveredPrivateFallbackNames.contains(widget.name)) {
      return true;
    }
    return false;
  }

  static bool _hasAnyFileQualifiedRecord(String privateName) {
    final String suffix = '::$privateName';
    for (final String entry in _coveredPrivateByFile) {
      if (entry.endsWith(suffix)) {
        return true;
      }
    }
    return false;
  }

  /// Strips generic type arguments from a `Type.toString()` value (for example,
  /// `'MyCard<String>'` -> `'MyCard'`).
  static String stripTypeArguments(String rawTypeName) {
    final int genericIdx = rawTypeName.indexOf('<');
    if (genericIdx < 0) {
      return rawTypeName.trim();
    }
    return rawTypeName.substring(0, genericIdx).trim();
  }
}

/// Registers a `flutter_test` test case that fails if any concrete widget in
/// `lib/` was not mounted during preceding `tester.testOverflows(...)` calls
/// (unless explicitly overridden).
///
/// Place this at the bottom of your overflow test file:
///
/// ```dart
/// void main() {
///   testWidgets('HomeScreen', (tester) async {
///     await tester.testOverflows(const HomeScreen());
///   });
///
///   testOverflowCoverage(
///     ignoreWidgets: const {'MyApp'},
///   );
/// }
/// ```
void testOverflowCoverage({
  String description = 'all lib/ widgets are covered by overflow tests',
  OverflowCoverageConfig? config,
  String? libDir,
  Set<String>? ignoreWidgets,
  List<String>? ignorePaths,
  bool? includePrivateWidgets,
  Set<String>? extraWidgetBaseClasses,
}) {
  test(description, () {
    OverflowTestCoverage.verify(
      config: config,
      libDir: libDir,
      ignoreWidgets: ignoreWidgets,
      ignorePaths: ignorePaths,
      includePrivateWidgets: includePrivateWidgets,
      extraWidgetBaseClasses: extraWidgetBaseClasses,
    );
  });
}
