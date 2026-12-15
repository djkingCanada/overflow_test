# `overflow_test`

Catch Flutter layout overflows across viewports, accessibility text scales, and interactive UI states — with exact `lib/` file/line diagnostics and actionable fix hints.

Standard `flutter test` runs use the blocky square `Ahem` font by default and dump 100+ lines of framework internals when a `RenderFlex` overflows. `overflow_test` replaces that noise with pinpointed diagnostics that show *which* child overflowed, where it lives in `lib/`, and how to fix it — making it fast for both human debugging and automated CI / AI coding loops.

## Why `overflow_test`?

- **Pinpointed `<-- CULPRIT` diagnostics:** Inspects live `RenderFlex` child geometry at the moment `FlutterError.onError` fires and maps `--track-widget-creation` straight to your `lib/...:line:col` coordinate, along with a concrete fix suggestion.
- **Viewport & text-scale matrix:** Sweeps your widget across phone, tablet, or desktop presets (`mobilePortrait`, `mobileAll`, `responsiveApp`, or custom sizes) and accessibility text scales (such as `1.35x`) in a single call.
- **Real proportional font metrics, zero bundled bloat:** Automatically loads `Roboto` + `MaterialIcons` from your local Flutter SDK cache so `flutter test`'s square `Ahem` font doesn't trigger false-positive text overflows.
- **Interactive & expandable UI states:** Automatically discovers and expands/collapses `ExpansionTile` widgets (`autoToggleExpandables: true`) and runs custom `LayoutInteraction` steps (opening drawers, dialogs, tabs, or bottom sheets) across every viewport.
- **App-wide widget coverage enforcement (`testOverflowCoverage()`):** Tracks every concrete `Widget` in `lib/` (including private dialogs, sheets, and error states) mounted during your overflow suite and fails `flutter test` if any widget was missed — unless explicitly overridden.
- **Fail-fast by default (`failFast: true`):** Stops on the first root-cause layout break so you (or your coding agent) fix one parent constraint bug per fast cycle instead of chasing cascading child errors. Pass `failFast: false` to collect all deduplicated violations at once.

## Installation

Add `overflow_test` to `dev_dependencies` in `pubspec.yaml`:

```yaml
dev_dependencies:
  flutter_test:
    sdk: flutter
  overflow_test: ^0.1.0
```

Then run `flutter pub get`.

## Quick Start

Call `tester.testOverflows(...)` inside any `testWidgets` block:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:overflow_test/overflow_test.dart';
import 'package:your_app/agenda_screen.dart';

void main() {
  testWidgets('AgendaScreen fits target viewports and text scales', (tester) async {
    await tester.testOverflows(const AgendaScreen());
  });
}
```

## Example Failure Output

Instead of scrolling through dozens of lines of render-object stack traces, failures give you a direct diagnosis:

```text
OverflowTestFailure at [Small Phone (320x568) @ textScale 1.35x | after expanding ExpansionTile("Needs Re-Commit")]:
  Violation: RenderFlex overflowed RIGHT by 27.4px
  Parent:    Row (lib/ui/agenda_row.dart:80:10) — available width: 288.0px
  Children:
    [0] Icon (24.0px, flex=0) (lib/ui/agenda_row.dart:81:12)
    [1] SizedBox (8.0px, flex=0) (lib/ui/agenda_row.dart:82:12)
    [2] Text("Carry over dentist appo…") (283.4px, flex=0) (lib/ui/agenda_row.dart:84:12) <-- CULPRIT (only 256.0px remained)
  Fix:       Wrap child [2] (Text("Carry over dentist appo…") at lib/ui/agenda_row.dart:84) in Expanded or Flexible, or switch Row to Wrap/SingleChildScrollView, then re-run this test.
```

## Suite-Wide Configuration (`test/flutter_test_config.dart`)

Configure your app's target form factors (and optional `ProviderScope`, `Theme`, or `wrapper`) once for your entire test suite so mobile-only apps aren't penalized on desktop widths:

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

## Testing Interactive States (`LayoutInteraction`)

Overflows often hide behind drawers, dialogs, tabs, or sheets. Pass `interactions` (and optional custom `targets`) to exercise dynamic states on every viewport and text scale — `overflow_test` handles bounded settling automatically so infinite animations like `CircularProgressIndicator` won't time out:

```dart
testWidgets('DashboardScreen and filter drawer fit all screens', (tester) async {
  await tester.testOverflows(
    const DashboardScreen(),
    targets: LayoutTargets.fromSizes(
      const [Size(360, 640), Size(412, 892), Size(1280, 800)],
      textScales: const [1.0, 1.35],
    ),
    interactions: [
      LayoutInteraction(
        label: 'after opening filter drawer',
        run: (tester) async {
          await tester.tap(find.byIcon(Icons.filter_list));
        },
      ),
    ],
  );
});
```

## Enforcing App-Wide Widget Coverage (`testOverflowCoverage`)

Every `tester.testOverflows(...)` call automatically records all `lib/` widgets mounted across initial, expanded, and interaction states. Add `testOverflowCoverage()` at the bottom of your overflow test file to fail `flutter test` if any concrete `Widget` in `lib/` was missed:

```dart
void main() {
  testWidgets('AgendaScreen', (tester) async {
    await tester.testOverflows(const AgendaScreen());
  });

  // Fails flutter test if any concrete Widget in lib/ was not mounted or overridden.
  testOverflowCoverage(
    ignoreWidgets: const {'MyApp'},
    ignorePaths: const ['lib/generated/**'],
  );
}
```

Override widgets or files that shouldn't require an overflow test:
- **Class-level:** `// overflow_test: ignore` (or `// overflow_test: ignore: root MaterialApp shell`) directly above the `class` declaration.
- **File-level:** `// overflow_test: ignore_file` anywhere in the file.
- **Suite-wide config:** `OverflowCoverageConfig.defaults` in `test/flutter_test_config.dart` (`ignoreWidgets`, `ignorePaths`, `includePrivateWidgets`).

## Bundled Agent Skill (`dart run skills@ get`)

`overflow_test` includes a progressive-disclosure `SKILL.md` under `skills/overflow_test/SKILL.md` compatible with Antigravity, Claude Code, Codex, and Cursor (`dart run skills@ get`), while its `stdout` failure output is 100% self-describing even without installing any skill.
