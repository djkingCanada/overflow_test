import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overflow_test/overflow_test.dart';

/// Example responsive card verified with `tester.testOverflows`.
class AgendaSummaryCard extends StatelessWidget {
  /// Creates an agenda summary card.
  const AgendaSummaryCard({required this.title, super.key});

  /// Event or task summary displayed inside the row.
  final String title;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: <Widget>[
            const Icon(Icons.schedule),
            const SizedBox(width: 8),
            Expanded(child: Text(title)),
          ],
        ),
      ),
    );
  }
}

void main() {
  // Optional: set suite-wide defaults once inside `test/flutter_test_config.dart`:
  OverflowTestConfig.defaults = const OverflowTestConfig(
    targets: LayoutTargets.mobilePortrait,
  );

  testWidgets('AgendaSummaryCard fits mobile viewports and text scales', (
    WidgetTester tester,
  ) async {
    await tester.testOverflows(
      const AgendaSummaryCard(
        title: 'Dentist appointment followed by afternoon sprint review',
      ),
    );
  });
}
