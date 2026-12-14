/// Headless multi-viewport and text-scale layout verification for Flutter widget tests,
/// formatted for fast AI coding and verification loops.
///
/// Call [OverflowTesterExtension.testOverflows] inside any `testWidgets` block to sweep
/// a screen or widget across portrait/landscape mobile, tablet, or desktop viewports,
/// accessibility text scales, and expanded `ExpansionTile` states:
///
/// ```dart
/// import 'package:flutter_test/flutter_test.dart';
/// import 'package:overflow_test/overflow_test.dart';
///
/// void main() {
///   testWidgets('Agenda screen has no layout overflows', (tester) async {
///     await tester.testOverflows(const AgendaScreen());
///   });
/// }
/// ```
///
/// Configure app-wide defaults once inside `test/flutter_test_config.dart` via
/// [OverflowTestConfig.defaults] (for example, locking a mobile-only app to
/// [LayoutTargets.mobilePortrait] instead of failing on desktop widths).
library;

export 'src/config.dart'
    show LayoutInteraction, OverflowTestConfig, OverflowWidgetWrapper;
export 'src/coverage.dart'
    show
        OverflowCoverageConfig,
        OverflowCoverageReport,
        OverflowTestCoverage,
        testOverflowCoverage;
export 'src/coverage_scanner.dart'
    show WidgetCoverageScanner, WidgetDeclaration;
export 'src/diagnosis.dart'
    show
        FlexChildDiagnostic,
        LayoutViolation,
        LayoutViolationKind,
        OverflowSweepResult,
        SourceLocation;
export 'src/fonts.dart' show OverflowTestFonts;
export 'src/targets.dart' show LayoutTargets, ViewportTarget;
export 'src/tester_extension.dart' show OverflowTesterExtension;
