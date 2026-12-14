import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overflow_test/overflow_test.dart';

void main() {
  tearDown(() {
    OverflowTestConfig.defaults = const OverflowTestConfig();
  });

  testWidgets('passes cleanly when responsive layout fits all targets', (
    WidgetTester tester,
  ) async {
    await tester.testOverflows(
      const Padding(
        padding: EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            Icon(Icons.check_circle),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'This sentence wraps cleanly across narrow 320px phones and 1.35x text scale.',
              ),
            ),
            Icon(Icons.chevron_right),
          ],
        ),
      ),
      targets: LayoutTargets.responsiveApp,
    );
  });

  testWidgets(
    'pinpoints unconstrained Text culprit inside Row even with trailing Icon',
    (WidgetTester tester) async {
      final OverflowSweepResult result = await tester.runOverflowSweep(
        const Row(
          children: <Widget>[
            Icon(Icons.calendar_today, size: 24),
            SizedBox(width: 8),
            Text(
              'Carry over dentist appointment and family groceries before 5 PM check-in',
            ),
            Icon(Icons.chevron_right, size: 24),
          ],
        ),
        config: const OverflowTestConfig(
          targets: LayoutTargets.mobilePortrait,
          failFast: true,
        ),
      );

      expect(result.hasViolations, isTrue);
      expect(result.violations, hasLength(1));

      final LayoutViolation violation = result.violations.first;
      expect(violation.kind, LayoutViolationKind.renderFlexOverflow);
      expect(violation.overflowEdge, 'RIGHT');
      expect(violation.parentWidgetDescription, 'Row');
      expect(violation.children, hasLength(4));

      // Child [2] (the long Text) must be flagged as culprit — NOT child [3] (the 24px trailing Icon)!
      expect(violation.children[2].isCulprit, isTrue);
      expect(violation.children[3].isCulprit, isFalse);
      expect(
        violation.children[2].widgetDescription,
        startsWith('Text("Carry over'),
      );
      expect(
        violation.children[2].location?.file,
        equals('test/overflow_test_test.dart'),
      );

      final String aiMessage = violation.formatForAi();
      expect(
          aiMessage, contains('OverflowTestFailure at [Small Phone (320x568)'));
      expect(aiMessage, contains('<-- CULPRIT'));
      expect(aiMessage, contains('test/overflow_test_test.dart:'));
      expect(aiMessage, contains('Wrap child [2]'));
    },
  );

  testWidgets(
    'catches overflow hidden inside a collapsed ExpansionTile when autoToggleExpandables is enabled',
    (WidgetTester tester) async {
      final OverflowSweepResult result = await tester.runOverflowSweep(
        ListView(
          children: const <Widget>[
            ExpansionTile(
              title: Text('Needs Re-Commit'),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.warning_amber),
                    Text(
                      'Hidden zombie task with an unconstrained description that overflows on expand',
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );

      expect(result.hasViolations, isTrue);
      expect(
        result.violations.first.interactionLabel,
        equals('after expanding ExpansionTile("Needs Re-Commit")'),
      );
      expect(
        result.violations.first.formatForAi(),
        contains('after expanding ExpansionTile("Needs Re-Commit")'),
      );
    },
  );

  testWidgets(
    'diagnoses unbounded ListView inside Column without cascading RenderBox noise',
    (WidgetTester tester) async {
      final OverflowSweepResult result = await tester.runOverflowSweep(
        Column(
          children: <Widget>[
            const Text('Header'),
            ListView(
              children: const <Widget>[
                ListTile(title: Text('Item A')),
              ],
            ),
          ],
        ),
      );

      expect(result.hasViolations, isTrue);
      expect(result.violations, hasLength(1));
      expect(
        result.violations.first.kind,
        equals(LayoutViolationKind.unboundedViewport),
      );
      expect(result.violations.first.fixSuggestion, contains('Expanded'));
    },
  );

  testWidgets(
    'failFast: false deduplicates identical source violations across multiple viewports',
    (WidgetTester tester) async {
      final OverflowSweepResult result = await tester.runOverflowSweep(
        const Row(
          children: <Widget>[
            SizedBox(width: 500, height: 20),
          ],
        ),
        config: const OverflowTestConfig(
          targets: LayoutTargets.mobilePortrait,
          failFast: false,
        ),
      );

      // 3 mobile viewports (all < 500px wide) × 2 text scales = 6 states.
      expect(result.checkedStatesCount, equals(6));
      expect(result.violations, hasLength(6));

      final String batchMessage = result.formatFailureMessage(failFast: false);
      expect(batchMessage,
          contains('1 unique layout issue(s) across 6 checked state(s)'));
      expect(batchMessage, contains('Also triggered at:'));
    },
  );

  testWidgets(
    'mobilePortrait preset ignores layouts that would only break on ultrawide monitors',
    (WidgetTester tester) async {
      Widget buildMobileOnlyWidget() {
        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            if (constraints.maxWidth > 1000) {
              // Deliberately broken on desktop widths (>1000px), valid on mobile.
              return const Row(
                children: <Widget>[SizedBox(width: 5000, height: 20)],
              );
            }
            return const Center(child: Text('Mobile UI'));
          },
        );
      }

      // Passes under default mobilePortrait preset!
      await tester.testOverflows(buildMobileOnlyWidget());

      // Fails when responsiveApp (including 1440x900 Desktop) is requested.
      final OverflowSweepResult desktopResult = await tester.runOverflowSweep(
        buildMobileOnlyWidget(),
        config: const OverflowTestConfig(targets: LayoutTargets.responsiveApp),
      );
      expect(desktopResult.hasViolations, isTrue);
      expect(desktopResult.violations.first.viewportDescription,
          contains('1440x900'));
    },
  );

  testWidgets(
    'handles infinite animations like CircularProgressIndicator without settle timeouts',
    (WidgetTester tester) async {
      await tester.testOverflows(
        const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Syncing calendar feeds...'),
          ],
        ),
        config: const OverflowTestConfig(
          settleTimeout: Duration(milliseconds: 250),
        ),
      );
    },
  );
}
