/// Source file coordinate captured via Flutter's widget-creation tracking.
class SourceLocation {
  /// Creates a source code coordinate for a widget declaration.
  const SourceLocation({
    required this.file,
    required this.line,
    required this.column,
    this.widgetName,
  });

  /// Workspace-relative or shortened path to the Dart source file.
  final String file;

  /// 1-based line number of the widget constructor call.
  final int line;

  /// 1-based column number of the widget constructor call.
  final int column;

  /// Optional widget class name recorded at the creation site.
  final String? widgetName;

  /// Compact `path:line:column` representation for AI/editor navigation.
  String get coordinate => '$file:$line:$column';

  /// Compact `path:line` representation for concise inline hints.
  String get shortCoordinate => '$file:$line';

  @override
  String toString() => coordinate;
}

/// Classification of layout and constraint errors caught during a sweep.
enum LayoutViolationKind {
  /// A `Row`, `Column`, or `Flex` exceeded its incoming main-axis constraint.
  renderFlexOverflow,

  /// A scrollable viewport received unbounded height or width inside a `Flex` or `ScrollView`.
  unboundedViewport,

  /// A `TextField` or `InputDecorator` received unbounded width inside a `Row`.
  unboundedInput,

  /// An `Expanded`, `Flexible`, or `Positioned` widget was placed under an invalid parent.
  parentDataMisuse,

  /// Another layout or rendering exception surfaced during `pump`.
  otherLayoutError,
}

/// Measured geometry and flex configuration of a direct child inside an overflowing `RenderFlex`.
class FlexChildDiagnostic {
  /// Creates a diagnostic snapshot for child [index] of a `RenderFlex`.
  const FlexChildDiagnostic({
    required this.index,
    required this.widgetDescription,
    required this.mainAxisExtent,
    required this.crossAxisExtent,
    required this.flex,
    required this.isCulprit,
    this.location,
    this.remainingBeforeChild,
  });

  /// 0-based child position inside the parent `Row`, `Column`, or `Flex`.
  final int index;

  /// Concise widget type (and short text preview when applicable).
  final String widgetDescription;

  /// Source location of this child widget inside user code, if tracked.
  final SourceLocation? location;

  /// Measured width (for horizontal flex) or height (for vertical flex) in logical pixels.
  final double mainAxisExtent;

  /// Measured cross-axis extent in logical pixels.
  final double crossAxisExtent;

  /// Flex factor (`0` means inflexible/unconstrained along the main axis when unbounded, or intrinsic/tight).
  final int flex;

  /// Whether this child was identified as the primary contributor to the overflow.
  final bool isCulprit;

  /// Remaining main-axis space available immediately before laying out this child, when known.
  final double? remainingBeforeChild;
}

/// Single actionable layout failure captured at a specific viewport, text scale, and UI state.
class LayoutViolation {
  /// Creates a structured layout violation diagnostic.
  const LayoutViolation({
    required this.kind,
    required this.viewportDescription,
    required this.textScale,
    required this.interactionLabel,
    required this.summary,
    required this.fixSuggestion,
    this.parentWidgetDescription,
    this.parentLocation,
    this.axisName,
    this.availableMainAxisExtent,
    this.overflowPixels,
    this.overflowEdge,
    this.children = const <FlexChildDiagnostic>[],
  });

  /// Category of constraint or overflow error.
  final LayoutViolationKind kind;

  /// Viewport name and logical dimensions (for example, `'Small Phone (320x568)'`).
  final String viewportDescription;

  /// Linear text scale factor active when the error occurred.
  final double textScale;

  /// UI state label (for example, `'initial'` or `'after expanding ExpansionTile("Details")'`).
  final String interactionLabel;

  /// One-line summary of the violation.
  final String summary;

  /// Concrete, actionable fix instruction tailored to the offending widget.
  final String fixSuggestion;

  /// Type name of the parent widget where the violation occurred (such as `'Row'` or `'Column'`).
  final String? parentWidgetDescription;

  /// User-code source coordinate of the parent widget, if available.
  final SourceLocation? parentLocation;

  /// Main axis dimension name (`'width'` or `'height'`).
  final String? axisName;

  /// Maximum available main-axis extent on the overflowing flex container.
  final double? availableMainAxisExtent;

  /// Exact overflow distance in logical pixels, when known.
  final double? overflowPixels;

  /// Overflow edge direction (`'RIGHT'`, `'BOTTOM'`, `'LEFT'`, or `'TOP'`).
  final String? overflowEdge;

  /// Direct children of an overflowing `RenderFlex`, ordered by index.
  final List<FlexChildDiagnostic> children;

  /// Deduplication key grouping identical source-level bugs across multiple viewports.
  String get deduplicationKey {
    final FlexChildDiagnostic? culprit =
        children.where((FlexChildDiagnostic c) => c.isCulprit).firstOrNull;
    final String loc =
        culprit?.location?.coordinate ?? parentLocation?.coordinate ?? summary;
    return '${kind.name}|$loc';
  }

  /// Formats a compact, self-describing diagnostic block optimized for AI coding loops.
  String formatForAi() {
    final StringBuffer buffer = StringBuffer();
    final String scaleStr =
        '${textScale.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '')}x';
    final String stateSuffix =
        interactionLabel == 'initial' ? '' : ' | $interactionLabel';

    buffer.writeln(
      'OverflowTestFailure at [$viewportDescription @ textScale $scaleStr$stateSuffix]:',
    );
    buffer.writeln('  Violation: $summary');

    if (parentWidgetDescription != null) {
      final String locPart =
          parentLocation != null ? ' (${parentLocation!.coordinate})' : '';
      final String availPart =
          availableMainAxisExtent != null && axisName != null
              ? ' — available $axisName: ${_px(availableMainAxisExtent!)}'
              : '';
      buffer.writeln('  Parent:    $parentWidgetDescription$locPart$availPart');
    }

    if (children.isNotEmpty) {
      buffer.writeln('  Children:');
      for (final FlexChildDiagnostic child in children) {
        final String locPart =
            child.location != null ? ' (${child.location!.coordinate})' : '';
        final String culpritPart = child.isCulprit
            ? ' <-- CULPRIT${child.remainingBeforeChild != null ? ' (only ${_px(child.remainingBeforeChild!)} remained)' : ''}'
            : '';
        buffer.writeln(
          '    [${child.index}] ${child.widgetDescription} '
          '(${_px(child.mainAxisExtent)}, flex=${child.flex})$locPart$culpritPart',
        );
      }
    }

    buffer.writeln('  Fix:       $fixSuggestion');
    return buffer.toString().trimRight();
  }

  static String _px(double value) => '${value.toStringAsFixed(1)}px';
}

/// Aggregate result returned by a non-throwing layout sweep (`runOverflowSweep`).
class OverflowSweepResult {
  /// Creates a sweep result recording total [checkedStatesCount] and any [violations].
  const OverflowSweepResult({
    required this.checkedStatesCount,
    required this.violations,
  });

  /// Total `(viewport × textScale × interaction)` states pumped during the sweep.
  final int checkedStatesCount;

  /// Captured layout violations in chronological order.
  final List<LayoutViolation> violations;

  /// Whether at least one layout violation was detected.
  bool get hasViolations => violations.isNotEmpty;

  /// Formats the failure output passed to `fail(...)` when [hasViolations] is `true`.
  String formatFailureMessage({required bool failFast}) {
    if (violations.isEmpty) {
      return '';
    }
    if (failFast || violations.length == 1) {
      return violations.first.formatForAi();
    }

    final Map<String, List<LayoutViolation>> grouped =
        <String, List<LayoutViolation>>{};
    for (final LayoutViolation v in violations) {
      grouped.putIfAbsent(v.deduplicationKey, () => <LayoutViolation>[]).add(v);
    }

    final StringBuffer buffer = StringBuffer();
    buffer.writeln(
      'OverflowTestFailure: ${grouped.length} unique layout issue(s) '
      'across $checkedStatesCount checked state(s):',
    );
    int idx = 1;
    for (final List<LayoutViolation> group in grouped.values) {
      buffer.writeln();
      buffer.writeln(
          '--- Issue #$idx (triggered in ${group.length} state(s)) ---');
      buffer.writeln(group.first.formatForAi());
      if (group.length > 1) {
        final String others = group
            .skip(1)
            .take(4)
            .map(
              (LayoutViolation v) => '${v.viewportDescription}@${v.textScale}x',
            )
            .join(', ');
        final String more =
            group.length > 5 ? ' (+${group.length - 5} more)' : '';
        buffer.writeln('  Also triggered at: $others$more');
      }
      idx++;
    }
    return buffer.toString().trimRight();
  }
}
