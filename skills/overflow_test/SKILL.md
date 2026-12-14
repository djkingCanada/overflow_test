---
name: overflow_test
description: >-
  Headless multi-viewport, accessibility text-scale, and expandable-state layout
  verification for Flutter widget tests. Use when verifying Flutter screens or
  widgets against RenderFlex overflows and unbounded constraint errors, or when
  fixing OverflowTestFailure diagnostics in a test-fix-test loop.
---

# `overflow_test` — AI Layout Verification Loop

Use `package:overflow_test/overflow_test.dart` inside `flutter test` to catch
`RenderFlex` overflows, unbounded `ScrollView`/`ListView` heights, unbounded
`TextField` widths, and hidden `ExpansionTile` layout bugs headlessly in
milliseconds — without launching an emulator, browser, or screenshot gallery.

## 1. Writing Layout Sweep Tests

Configure suite-wide target viewports once in `test/flutter_test_config.dart` so
mobile-only apps aren't penalized on desktop widths:

```dart
import 'dart:async';
import 'package:overflow_test/overflow_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  OverflowTestConfig.defaults = const OverflowTestConfig(
    targets: LayoutTargets.mobilePortrait, // or LayoutTargets.responsiveApp
  );
  await testMain();
}
```

Then verify any screen or widget in one line:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:overflow_test/overflow_test.dart';

void main() {
  testWidgets('CheckoutScreen fits target viewports', (tester) async {
    await tester.testOverflows(const CheckoutScreen());
  });
}
```

## 2. Fixing `OverflowTestFailure` in a `test -> fix -> test` Loop

`overflow_test` runs with `failFast: true` by default because a single parent
constraint bug in Flutter often cascades into multiple downstream errors.

When `flutter test` fails with `OverflowTestFailure`:
1. Read the `<-- CULPRIT` line and exact `lib/...:line:col` coordinate in `stdout`.
2. Apply the single minimal constraint fix indicated by `Fix:` (typically wrapping
   the `flex=0` culprit child in `Expanded` or `Flexible`, or constraining an
   unbounded `ListView` inside a `Column` with `Expanded`).
3. Re-run `flutter test` immediately before editing other widgets.

## 3. Enforcing Widget Coverage (`testOverflowCoverage`)

Add `testOverflowCoverage()` at the end of your overflow test file (or call `OverflowTestCoverage.verify()` in `tearDownAll`) so `flutter test` fails whenever a concrete `Widget` in `lib/` was never mounted during an overflow sweep:

```dart
void main() {
  testWidgets('CheckoutScreen fits target viewports', (tester) async {
    await tester.testOverflows(const CheckoutScreen());
  });

  testOverflowCoverage(
    ignoreWidgets: const {'MyApp'},
  );
}
```

When `OverflowCoverageFailure` lists uncovered widgets (including private widgets like `_ErrorBanner` or `_ConfirmDialog`), either:
- Add a `tester.testOverflows(...)` test or `LayoutInteraction` that mounts the widget, OR
- Override it with `// overflow_test: ignore: <reason>` above the class, `// overflow_test: ignore_file` at the top of the file, or `ignoreWidgets` / `ignorePaths` in `OverflowCoverageConfig`.


## 3. Enforcing Widget Coverage (`testOverflowCoverage`)

Add `testOverflowCoverage()` at the end of your overflow test file (or call `OverflowTestCoverage.verify()` in `tearDownAll`) so `flutter test` fails whenever a concrete `Widget` in `lib/` was never mounted during an overflow sweep:

```dart
void main() {
  testWidgets('CheckoutScreen fits target viewports', (tester) async {
    await tester.testOverflows(const CheckoutScreen());
  });

  testOverflowCoverage(
    ignoreWidgets: const {'MyApp'},
  );
}
```

When `OverflowCoverageFailure` lists uncovered widgets (including private widgets like `_ErrorBanner` or `_ConfirmDialog`), either:
- Add a `tester.testOverflows(...)` test or `LayoutInteraction` that mounts the widget, OR
- Override it with `// overflow_test: ignore: <reason>` above the class, `// overflow_test: ignore_file` at the top of the file, or `ignoreWidgets` / `ignorePaths` in `OverflowCoverageConfig`.


