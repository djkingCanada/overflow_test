# `overflow_test`

Headless multi-viewport, accessibility text-scale, and expandable-UI layout verification for Flutter widget tests — **designed specifically for fast AI coding & verification loops ("UX for AI")**.

## Why `overflow_test`?

In HTML/CSS, layout overflows fail silently unless an AI agent boots a headless browser and burns multimodal tokens inspecting screenshots. Flutter's rendering engine throws real constraint exceptions, **but**:
- Stock `flutter test` dumps 100+ lines of framework internals without identifying *which* child inside a `Row` or `Column` caused the overflow, and defaults to the blocky square `Ahem` font (causing false-positive text overflows).
- Human-oriented CI helpers batch-report *"screen overflowed by 27px on iPhone SE"*, forcing smaller or local models (like Gemma) to guess which widget to edit across multi-error cascades.

`overflow_test` turns layout verification into a deterministic, sub-second `test -> fix -> test` loop:

1. **Fail-fast by default (`failFast: true`):** Stops on the first root-cause violation so AI agents fix one constraint bug per ~300ms cycle instead of chasing cascading child errors.
2. **Live `RenderBox` culprit math + user `lib/` coordinates:** Inspects the mounted `RenderFlex` children at the moment `FlutterError.onError` fires and maps `--track-widget-creation` metadata back to your source file:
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
3. **Automatic expand/collapse state sweeps:** Discovers collapsed `ExpansionTile` widgets, taps to expand, verifies layout, and collapses back — plus custom `LayoutInteraction` steps.
4. **Form-factor presets (`mobilePortrait`, `mobileAll`, `responsiveApp`):** Mobile-only apps won't fail just because they don't stretch to an ultrawide desktop monitor.
5. **Real proportional font metrics, zero bundled bloat:** Automatically loads `Roboto` + `MaterialIcons` from your local Flutter SDK cache so `Ahem` square glyphs don't trigger false overflows.

## Quick Start

Add `overflow_test` to `dev_dependencies`:

```yaml
dev_dependencies:
  overflow_test: ^0.1.0
```

Verify any screen or widget in one line:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:overflow_test/overflow_test.dart';

void main() {
  testWidgets('AgendaScreen fits target mobile viewports', (tester) async {
    await tester.testOverflows(const AgendaScreen());
  });
}
```

## Suite-Wide Configuration (`test/flutter_test_config.dart`)

Set your app's target form factors (and optional Riverpod/Provider/Theme wrappers) once for your entire repo:

```dart
import 'dart:async';
import 'package:overflow_test/overflow_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  OverflowTestConfig.defaults = OverflowTestConfig(
    targets: LayoutTargets.mobilePortrait, // or LayoutTargets.responsiveApp
  );
  await testMain();
}
```

Custom viewport sizes and interactions can also be supplied per test:

```dart
await tester.testOverflows(
  const DashboardScreen(),
  targets: LayoutTargets.fromSizes(
    const [Size(360, 640), Size(412, 892), Size(1280, 800)],
    textScales: const [1.0, 1.5],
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
```

## Failing on Untested Widgets (`testOverflowCoverage`)

Every `tester.testOverflows(...)` call automatically records all `lib/` widgets mounted across its initial, expanded, and interaction states. Add `testOverflowCoverage()` at the bottom of your overflow test file to fail `flutter test` if any concrete widget in `lib/` was missed:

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

Override individual widgets or files directly in source code when a widget shouldn't require an overflow test:
- Class-level: `// overflow_test: ignore` (or `// overflow_test: ignore: thin MaterialApp shell`) directly above the `class` declaration.
- File-level: `// overflow_test: ignore_file` anywhere in the file.
- Config-level: `OverflowCoverageConfig.defaults` in `test/flutter_test_config.dart` (`ignoreWidgets`, `ignorePaths`, `includePrivateWidgets`).

## Bundled Agent Skill (`dart run skills@ get`)

`overflow_test` includes a progressive-disclosure `SKILL.md` under `skills/overflow_test/SKILL.md` compatible with Antigravity, Claude Code, Codex, and Cursor (`dart run skills@ get`), while its `stdout` failure output is 100% self-describing even without installing any skill.
