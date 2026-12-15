## 0.1.1

- Improved `README.md` structure, scannability, and examples for `pub.dev`.

## 0.1.0

- Initial release of `overflow_test`:
  - `tester.testOverflows(...)` and `tester.runOverflowSweep(...)` extension methods on `WidgetTester`.
  - Fail-fast AI-oriented `OverflowTestFailure` formatter with live `RenderFlex` child geometry (`<-- CULPRIT`) and `--track-widget-creation` user source coordinates (`lib/...:line:col`).
  - Automatic `ExpansionTile` expand/collapse verification (`autoToggleExpandables: true`) and custom `LayoutInteraction` callbacks.
  - Built-in `LayoutTargets` presets (`mobilePortrait`, `mobileAll`, `responsiveApp`, and `LayoutTargets.fromSizes`) configurable once per suite via `OverflowTestConfig.defaults`.
  - Automatic proportional `Roboto` + `MaterialIcons` font loading from the host Flutter SDK cache to prevent `Ahem` square-glyph false positives.
  - Built-in widget coverage enforcement (`testOverflowCoverage()`, `OverflowTestCoverage.verify()`) with inline (`// overflow_test: ignore`, `// overflow_test: ignore_file`) and config (`ignoreWidgets`, `ignorePaths`) overrides so `flutter test` fails on untested widgets in `lib/`.
  - Bundled `skills/overflow_test/SKILL.md` for `dart run skills@ get`.
