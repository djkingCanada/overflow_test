import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overflow_test/overflow_test.dart';

class _SampleCoveredPrivate extends StatelessWidget {
  const _SampleCoveredPrivate();

  @override
  Widget build(BuildContext context) => const Text('covered private');
}

class _SampleHiddenInTile extends StatelessWidget {
  const _SampleHiddenInTile();

  @override
  Widget build(BuildContext context) => const Text('expanded private');
}

class SamplePublicScreen extends StatelessWidget {
  const SamplePublicScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: const <Widget>[
        _SampleCoveredPrivate(),
        ExpansionTile(
          title: Text('More'),
          children: <Widget>[
            _SampleHiddenInTile(),
          ],
        ),
      ],
    );
  }
}

void main() {
  setUp(() {
    OverflowTestCoverage.reset();
    OverflowCoverageConfig.defaults = const OverflowCoverageConfig();
  });

  group('WidgetCoverageScanner', () {
    test(
        'discovers concrete widgets including transitive subclasses and skips abstract/non-visual widgets',
        () {
      final List<WidgetDeclaration> found = WidgetCoverageScanner.scanSources(
        <String, String>{
          'lib/ui/cards.dart': '''
import 'package:flutter/material.dart';

abstract class BaseCard extends StatelessWidget {
  const BaseCard({super.key});
}

class TaskCard extends BaseCard {
  const TaskCard({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}

sealed class SealedBanner extends StatelessWidget {
  const SealedBanner({super.key});
}

class MyInherited extends InheritedWidget {
  const MyInherited({super.key, required super.child});
  @override
  bool updateShouldNotify(covariant InheritedWidget oldWidget) => false;
}

class _PrivateBadge extends StatefulWidget {
  const _PrivateBadge();
  @override
  State<_PrivateBadge> createState() => _PrivateBadgeState();
}

class _PrivateBadgeState extends State<_PrivateBadge> {
  @override
  Widget build(BuildContext context) => const SizedBox();
}

class RiverpodPanel extends ConsumerWidget {
  const RiverpodPanel({super.key});
  @override
  Widget build(BuildContext context, dynamic ref) => const SizedBox();
}
''',
        },
      );

      expect(
        found.map((WidgetDeclaration w) => w.name).toList(),
        equals(<String>['TaskCard', '_PrivateBadge', 'RiverpodPanel']),
      );
      expect(found[0].line, equals(7));
      expect(found[1].isPrivate, isTrue);
    });

    test('ignores class declarations inside comments and string literals', () {
      final List<WidgetDeclaration> found = WidgetCoverageScanner.scanSources(
        <String, String>{
          'lib/ui/fake.dart': r'''
// class CommentedOut extends StatelessWidget {}
/*
  /* nested comment */
  class BlockCommented extends StatefulWidget {}
*/
const String snippet = """
class InTripleString extends StatelessWidget {}
""";
const String rawSnippet = r'class InRawString extends StatelessWidget {}';

class RealWidget extends StatelessWidget {
  const RealWidget({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''',
        },
      );

      expect(
        found.map((WidgetDeclaration w) => w.name).toList(),
        equals(<String>['RealWidget']),
      );
    });

    test('parses inline class ignore and file-level ignore directives', () {
      final List<WidgetDeclaration> found = WidgetCoverageScanner.scanSources(
        <String, String>{
          'lib/ui/overrides.dart': '''
// overflow_test: ignore: thin MaterialApp shell
/// Documentation comment between ignore and class.
@immutable
class AppShell extends StatelessWidget {
  const AppShell({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}

// overflow_test: ignore
class DebugBanner extends StatelessWidget {
  const DebugBanner({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}

class UnignoredWidget extends StatelessWidget {
  const UnignoredWidget({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''',
          'lib/ui/ignored_file.dart': '''
// overflow_test: ignore_file: legacy prototype screen
class LegacyScreen extends StatelessWidget {
  const LegacyScreen({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox();
}
''',
        },
      );

      final Map<String, WidgetDeclaration> byName = <String, WidgetDeclaration>{
        for (final WidgetDeclaration w in found) w.name: w,
      };
      expect(byName['AppShell']!.isIgnoredByComment, isTrue);
      expect(
          byName['AppShell']!.ignoreReason, equals('thin MaterialApp shell'));
      expect(byName['DebugBanner']!.isIgnoredByComment, isTrue);
      expect(byName['UnignoredWidget']!.isIgnoredByComment, isFalse);
      expect(byName['LegacyScreen']!.isIgnoredByComment, isTrue);
    });

    test('supports ignorePaths globs and includePrivateWidgets toggle', () {
      final Map<String, String> sources = <String, String>{
        'lib/ui/home.dart': '''
class HomeScreen extends StatelessWidget {}
class _HomeHeader extends StatelessWidget {}
''',
        'lib/generated/auto.dart': '''
class GeneratedWidget extends StatelessWidget {}
''',
      };

      final List<WidgetDeclaration> filtered =
          WidgetCoverageScanner.scanSources(
        sources,
        includePrivateWidgets: false,
        ignorePaths: const <String>['lib/generated/**'],
      );
      expect(
        filtered.map((WidgetDeclaration w) => w.name).toList(),
        equals(<String>['HomeScreen']),
      );
    });
  });

  group('OverflowTestCoverage runtime tracking & verification', () {
    testWidgets(
      'records public and private widgets mounted during testOverflows including expanded tiles',
      (WidgetTester tester) async {
        await tester.testOverflows(
          const SamplePublicScreen(),
          targets: LayoutTargets.fromSizes(
            const <Size>[Size(390, 844)],
            textScales: const <double>[1.0],
          ),
        );

        final OverflowCoverageReport report = OverflowTestCoverage.analyze(
          sourceFilesOverride: <String, String>{
            'test/overflow_coverage_test.dart': '''
class _SampleCoveredPrivate extends StatelessWidget {}
class _SampleHiddenInTile extends StatelessWidget {}
class SamplePublicScreen extends StatelessWidget {}
class _UntestedPrivateDialog extends StatelessWidget {}
''',
            'lib/other_screen.dart': '''
class _SampleCoveredPrivate extends StatelessWidget {}
class UntestedExportSheet extends StatelessWidget {}
// overflow_test: ignore: thin wrapper
class OverriddenShell extends StatelessWidget {}
''',
          },
        );

        expect(
          report.coveredWidgets.map((WidgetDeclaration w) => w.qualifiedKey),
          containsAll(<String>[
            'test/overflow_coverage_test.dart::SamplePublicScreen',
            'test/overflow_coverage_test.dart::_SampleCoveredPrivate',
            'test/overflow_coverage_test.dart::_SampleHiddenInTile',
          ]),
        );

        // Same-named private widget in another file must NOT be falsely covered!
        expect(
          report.uncoveredWidgets.map((WidgetDeclaration w) => w.qualifiedKey),
          containsAll(<String>[
            'test/overflow_coverage_test.dart::_UntestedPrivateDialog',
            'lib/other_screen.dart::_SampleCoveredPrivate',
            'lib/other_screen.dart::UntestedExportSheet',
          ]),
        );
        expect(
          report.ignoredWidgets.map((WidgetDeclaration w) => w.name),
          equals(<String>['OverriddenShell']),
        );
        expect(report.hasUncovered, isTrue);

        final String message = report.formatFailureMessage();
        expect(message, contains('OverflowCoverageFailure: 3 of 7 widget(s)'));
        expect(message, contains('(1 overridden)'));
        expect(
            message, contains('UntestedExportSheet (lib/other_screen.dart:2)'));
        expect(message, contains('// overflow_test: ignore'));
      },
    );

    test(
        'verify throws TestFailure when uncovered widgets remain and passes when overridden',
        () {
      OverflowTestCoverage.recordMountedWidget(typeName: 'CoveredScreen');

      final Map<String, String> sources = <String, String>{
        'lib/screens.dart': '''
class CoveredScreen extends StatelessWidget {}
class MissingModal extends StatelessWidget {}
''',
      };

      expect(
        () => OverflowTestCoverage.verify(sourceFilesOverride: sources),
        throwsA(isA<TestFailure>()),
      );

      final OverflowCoverageReport overriddenReport =
          OverflowTestCoverage.verify(
        sourceFilesOverride: sources,
        ignoreWidgets: const <String>{'MissingModal'},
      );
      expect(overriddenReport.hasUncovered, isFalse);
      expect(overriddenReport.ignoredWidgets, hasLength(1));
    });
  });
}
