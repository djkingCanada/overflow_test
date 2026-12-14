import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'diagnosis.dart';

const String _inspectorGroup = 'overflow_test_inspector_group';

/// Extracts structured, AI-ready [LayoutViolation] diagnostics from live Flutter error details.
class LayoutErrorInspector {
  LayoutErrorInspector._();

  /// Inspects [details] immediately while the offending `Element` and `RenderObject` remain mounted.
  ///
  /// Returns `null` if [details] is a cascading secondary symptom (such as
  /// `'RenderBox was not laid out'`) that follows an earlier primary constraint violation.
  static LayoutViolation? inspect({
    required FlutterErrorDetails details,
    required String viewportDescription,
    required double textScale,
    required String interactionLabel,
    required bool hasPriorViolationInFrame,
  }) {
    final String fullText = details.exceptionAsString();

    // Suppress secondary cascade noise when a primary constraint error already fired this frame.
    if (hasPriorViolationInFrame &&
        !fullText.contains('A RenderFlex overflowed by')) {
      return null;
    }

    final List<DiagnosticsNode> nodes = _collectDiagnosticsNodes(details);
    final Element? offendingElement = _extractDebugCreatorElement(nodes);

    if (fullText.contains('A RenderFlex overflowed by')) {
      return _inspectRenderFlexOverflow(
        fullText: fullText,
        nodes: nodes,
        offendingElement: offendingElement,
        viewportDescription: viewportDescription,
        textScale: textScale,
        interactionLabel: interactionLabel,
      );
    }

    if (fullText.contains('Vertical viewport was given unbounded height') ||
        fullText.contains('Horizontal viewport was given unbounded width')) {
      final bool isVertical = fullText.contains('Vertical viewport');
      final String axis = isVertical ? 'height' : 'width';
      final Element? userEl = offendingElement != null
          ? _nearestUserElement(offendingElement, stopAt: null)
          : null;
      final SourceLocation? loc =
          userEl != null ? _extractLocation(userEl) : null;
      final String targetDesc = userEl != null
          ? _describeWidget(userEl.widget)
          : 'ScrollView / ListView';
      final String where = loc != null ? ' at ${loc.shortCoordinate}' : '';
      return LayoutViolation(
        kind: LayoutViolationKind.unboundedViewport,
        viewportDescription: viewportDescription,
        textScale: textScale,
        interactionLabel: interactionLabel,
        summary:
            '${isVertical ? 'Vertical' : 'Horizontal'} viewport given unbounded $axis',
        parentWidgetDescription: targetDesc,
        parentLocation: loc,
        fixSuggestion:
            'Wrap $targetDesc$where in Expanded (inside a Column/Row) or SizedBox with a finite $axis, then re-run this test.',
      );
    }

    if (fullText.contains('InputDecorator') &&
        fullText.contains('unbounded width')) {
      final Element? userEl = offendingElement != null
          ? _nearestUserElement(offendingElement, stopAt: null)
          : null;
      final SourceLocation? loc =
          userEl != null ? _extractLocation(userEl) : null;
      final String where = loc != null ? ' at ${loc.shortCoordinate}' : '';
      return LayoutViolation(
        kind: LayoutViolationKind.unboundedInput,
        viewportDescription: viewportDescription,
        textScale: textScale,
        interactionLabel: interactionLabel,
        summary:
            'TextField / InputDecorator given unbounded width inside a Row',
        parentWidgetDescription:
            userEl != null ? _describeWidget(userEl.widget) : 'TextField',
        parentLocation: loc,
        fixSuggestion:
            'Wrap the TextField / TextFormField$where in Expanded or Flexible inside its parent Row, then re-run this test.',
      );
    }

    if (fullText.contains('Incorrect use of ParentDataWidget')) {
      final Element? userEl = offendingElement != null
          ? _nearestUserElement(offendingElement, stopAt: null)
          : null;
      final SourceLocation? loc =
          userEl != null ? _extractLocation(userEl) : null;
      final String where = loc != null ? ' at ${loc.shortCoordinate}' : '';
      return LayoutViolation(
        kind: LayoutViolationKind.parentDataMisuse,
        viewportDescription: viewportDescription,
        textScale: textScale,
        interactionLabel: interactionLabel,
        summary:
            'Incorrect use of ParentDataWidget (Expanded/Flexible/Positioned)',
        parentWidgetDescription:
            userEl != null ? _describeWidget(userEl.widget) : null,
        parentLocation: loc,
        fixSuggestion:
            'Ensure Expanded/Flexible$where is a direct child of Row, Column, or Flex (and Positioned is a direct child of Stack), then re-run this test.',
      );
    }

    final Element? userEl = offendingElement != null
        ? _nearestUserElement(offendingElement, stopAt: null)
        : null;
    final SourceLocation? loc =
        userEl != null ? _extractLocation(userEl) : null;
    final String firstLine = fullText.split('\n').first.trim();
    return LayoutViolation(
      kind: LayoutViolationKind.otherLayoutError,
      viewportDescription: viewportDescription,
      textScale: textScale,
      interactionLabel: interactionLabel,
      summary: firstLine.isEmpty ? 'Unhandled Flutter layout error' : firstLine,
      parentWidgetDescription:
          userEl != null ? _describeWidget(userEl.widget) : null,
      parentLocation: loc,
      fixSuggestion: loc != null
          ? 'Inspect layout constraints around ${loc.coordinate} and re-run this test.'
          : 'Inspect parent layout constraints for the widget under test and re-run this test.',
    );
  }

  static LayoutViolation _inspectRenderFlexOverflow({
    required String fullText,
    required List<DiagnosticsNode> nodes,
    required Element? offendingElement,
    required String viewportDescription,
    required double textScale,
    required String interactionLabel,
  }) {
    final RegExp matchRegex = RegExp(
      r'A RenderFlex overflowed by ([0-9.]+) pixels on the (right|bottom|left|top)',
      caseSensitive: false,
    );
    final RegExpMatch? match = matchRegex.firstMatch(fullText);
    final double? overflowPx =
        match != null ? double.tryParse(match.group(1) ?? '') : null;
    final String? edge = match?.group(2)?.toUpperCase();

    final RenderFlex? renderFlex = _extractRenderFlex(nodes, offendingElement);
    final Element? flexElement =
        _resolveFlexElement(renderFlex, offendingElement);
    final Element? userParentElement = flexElement != null
        ? (_isUserElement(flexElement)
            ? flexElement
            : _nearestUserElement(flexElement, stopAt: null))
        : null;
    final SourceLocation? parentLoc =
        userParentElement != null ? _extractLocation(userParentElement) : null;

    if (renderFlex == null) {
      final String summary = overflowPx != null && edge != null
          ? 'RenderFlex overflowed $edge by ${overflowPx.toStringAsFixed(1)}px'
          : fullText.split('\n').first.trim();
      return LayoutViolation(
        kind: LayoutViolationKind.renderFlexOverflow,
        viewportDescription: viewportDescription,
        textScale: textScale,
        interactionLabel: interactionLabel,
        summary: summary,
        parentWidgetDescription:
            userParentElement?.widget.runtimeType.toString() ?? 'Flex',
        parentLocation: parentLoc,
        overflowPixels: overflowPx,
        overflowEdge: edge,
        fixSuggestion:
            'Wrap unconstrained child widgets inside ${parentLoc?.shortCoordinate ?? 'the overflowing Row/Column'} in Expanded or Flexible.',
      );
    }

    final bool isHorizontal = renderFlex.direction == Axis.horizontal;
    final String axisName = isHorizontal ? 'width' : 'height';
    final double available =
        isHorizontal ? renderFlex.size.width : renderFlex.size.height;

    final List<_RawChildEntry> rawChildren = <_RawChildEntry>[];
    RenderBox? child = renderFlex.firstChild;
    int index = 0;
    while (child != null) {
      final ParentData? pd = child.parentData;
      final int flexFactor = pd is FlexParentData ? (pd.flex ?? 0) : 0;
      final double mainExtent = child.hasSize
          ? (isHorizontal ? child.size.width : child.size.height)
          : 0.0;
      final double crossExtent = child.hasSize
          ? (isHorizontal ? child.size.height : child.size.width)
          : 0.0;

      final Element? rawChildEl = _elementFromRenderObject(child);
      final Element? slotUserEl = rawChildEl != null
          ? _outermostUserElementInSlot(rawChildEl, flexElement: flexElement)
          : null;
      final SourceLocation? childLoc =
          slotUserEl != null ? _extractLocation(slotUserEl) : null;
      final String desc = slotUserEl != null
          ? _describeWidget(slotUserEl.widget)
          : (rawChildEl != null
              ? _describeWidget(rawChildEl.widget)
              : child.runtimeType.toString());

      rawChildren.add(
        _RawChildEntry(
          index: index,
          description: desc,
          location: childLoc,
          mainExtent: mainExtent,
          crossExtent: crossExtent,
          flex: flexFactor,
        ),
      );

      child = pd is FlexParentData ? pd.nextSibling : null;
      index++;
    }

    final int culpritIndex = _pickCulpritChildIndex(rawChildren);
    final double otherChildrenTotal = rawChildren
        .where((_RawChildEntry e) => e.index != culpritIndex)
        .fold<double>(
          0.0,
          (double sum, _RawChildEntry e) => sum + e.mainExtent,
        );
    final double spacingTotal = rawChildren.length > 1
        ? renderFlex.spacing * (rawChildren.length - 1)
        : 0.0;
    final double remainingForCulprit =
        math.max(0.0, available - otherChildrenTotal - spacingTotal);

    final List<FlexChildDiagnostic> diagnostics = <FlexChildDiagnostic>[
      for (final _RawChildEntry entry in rawChildren)
        FlexChildDiagnostic(
          index: entry.index,
          widgetDescription: entry.description,
          location: entry.location,
          mainAxisExtent: entry.mainExtent,
          crossAxisExtent: entry.crossExtent,
          flex: entry.flex,
          isCulprit: entry.index == culpritIndex,
          remainingBeforeChild:
              entry.index == culpritIndex ? remainingForCulprit : null,
        ),
    ];

    final FlexChildDiagnostic? culprit =
        culpritIndex >= 0 ? diagnostics[culpritIndex] : null;
    final String flexType = flexElement?.widget.runtimeType.toString() ??
        (isHorizontal ? 'Row' : 'Column');
    final bool isCompositeParent =
        userParentElement != null && userParentElement != flexElement;
    final String? compositeType = isCompositeParent
        ? userParentElement.widget.runtimeType.toString()
        : null;
    final String parentDisplay =
        compositeType != null ? '$flexType inside $compositeType' : flexType;
    final String computedEdge = edge ?? (isHorizontal ? 'RIGHT' : 'BOTTOM');
    final double totalRequested = rawChildren.fold<double>(
          0.0,
          (double sum, _RawChildEntry e) => sum + e.mainExtent,
        ) +
        spacingTotal;
    final double effectiveOverflow =
        overflowPx ?? math.max(0.0, totalRequested - available);
    final bool hasCrushedFlexChild = rawChildren.any(
      (_RawChildEntry e) => e.flex > 0 && e.mainExtent <= 0.5,
    );

    final String fix = _buildFlexFixSuggestion(
      isHorizontal: isHorizontal,
      parentType: flexType,
      compositeParentType: compositeType,
      parentLocation: parentLoc,
      availableExtent: available,
      hasCrushedFlexChild: hasCrushedFlexChild,
      culprit: culprit,
    );

    return LayoutViolation(
      kind: LayoutViolationKind.renderFlexOverflow,
      viewportDescription: viewportDescription,
      textScale: textScale,
      interactionLabel: interactionLabel,
      summary:
          'RenderFlex overflowed $computedEdge by ${effectiveOverflow.toStringAsFixed(1)}px',
      parentWidgetDescription: parentDisplay,
      parentLocation: parentLoc,
      axisName: axisName,
      availableMainAxisExtent: available,
      overflowPixels: effectiveOverflow,
      overflowEdge: computedEdge,
      children: diagnostics,
      fixSuggestion: fix,
    );
  }

  static int _pickCulpritChildIndex(List<_RawChildEntry> children) {
    if (children.isEmpty) {
      return -1;
    }
    int bestIndex = -1;
    double bestExtent = -1.0;
    for (final _RawChildEntry child in children) {
      if (child.flex == 0 && child.mainExtent > bestExtent) {
        bestExtent = child.mainExtent;
        bestIndex = child.index;
      }
    }
    if (bestIndex >= 0) {
      return bestIndex;
    }
    for (final _RawChildEntry child in children) {
      if (child.mainExtent > bestExtent) {
        bestExtent = child.mainExtent;
        bestIndex = child.index;
      }
    }
    return bestIndex;
  }

  static String _buildFlexFixSuggestion({
    required bool isHorizontal,
    required String parentType,
    required String? compositeParentType,
    required SourceLocation? parentLocation,
    required double availableExtent,
    required bool hasCrushedFlexChild,
    required FlexChildDiagnostic? culprit,
  }) {
    final String parentWhere =
        parentLocation != null ? ' at ${parentLocation.shortCoordinate}' : '';

    if (compositeParentType != null) {
      final String segHint = compositeParentType.startsWith('SegmentedButton')
          ? 'set showSelectedIcon: false, reduce segment padding/labels, or '
          : '';
      return '$compositeParentType$parentWhere ran out of ${isHorizontal ? 'horizontal' : 'vertical'} space '
          '(internal $parentType received only ${availableExtent.toStringAsFixed(1)}px'
          '${hasCrushedFlexChild ? ', crushing flex label children to 0px' : ''}). '
          'Either ${segHint}wrap $compositeParentType in a scrollable container / wider layout, then re-run this test.';
    }

    if (hasCrushedFlexChild && availableExtent < 36.0) {
      return '$parentType$parentWhere received only ${availableExtent.toStringAsFixed(1)}px total '
          '(crushing its Expanded/Flexible sibling to 0px). Widen or make the ancestor container scrollable, '
          'or wrap child [${culprit?.index ?? 0}] in Flexible, then re-run this test.';
    }

    if (culprit != null) {
      final String where = culprit.location != null
          ? ' at ${culprit.location!.shortCoordinate}'
          : '';
      if (isHorizontal) {
        return 'Wrap child [${culprit.index}] (${culprit.widgetDescription}$where) in Expanded or Flexible, or switch $parentType to Wrap/SingleChildScrollView, then re-run this test.';
      }
      return 'Wrap child [${culprit.index}] (${culprit.widgetDescription}$where) in Expanded/Flexible, or make $parentType${parentLocation != null ? ' (${parentLocation.shortCoordinate})' : ''} scrollable with SingleChildScrollView/ListView, then re-run this test.';
    }
    return 'Constrain children of $parentType$parentWhere with Expanded/Flexible or a scrollable container, then re-run this test.';
  }

  static List<DiagnosticsNode> _collectDiagnosticsNodes(
    FlutterErrorDetails details,
  ) {
    final List<DiagnosticsNode> result = <DiagnosticsNode>[];
    final Object exception = details.exception;
    if (exception is FlutterError) {
      result.addAll(exception.diagnostics);
    }
    if (details.informationCollector != null) {
      result.addAll(details.informationCollector!());
    }
    return result;
  }

  static Element? _extractDebugCreatorElement(List<DiagnosticsNode> nodes) {
    for (final DiagnosticsNode node in nodes) {
      final Object? val = node.value;
      if (val is DebugCreator) {
        return val.element;
      }
      if (val is RenderObject) {
        final Element? el = _elementFromRenderObject(val);
        if (el != null) {
          return el;
        }
      }
    }
    return null;
  }

  static RenderFlex? _extractRenderFlex(
    List<DiagnosticsNode> nodes,
    Element? offendingElement,
  ) {
    if (offendingElement != null) {
      final RenderObject? ro = offendingElement.renderObject;
      if (ro is RenderFlex) {
        return ro;
      }
    }
    for (final DiagnosticsNode node in nodes) {
      final Object? val = node.value;
      if (val is RenderFlex) {
        return val;
      }
      if (val is DebugCreator && val.element.renderObject is RenderFlex) {
        return val.element.renderObject! as RenderFlex;
      }
    }
    return null;
  }

  static Element? _resolveFlexElement(
    RenderFlex? renderFlex,
    Element? offendingElement,
  ) {
    if (renderFlex != null) {
      final Element? fromRo = _elementFromRenderObject(renderFlex);
      if (fromRo != null) {
        return fromRo;
      }
    }
    return offendingElement;
  }

  static Element? _elementFromRenderObject(RenderObject renderObject) {
    final Object? creator = renderObject.debugCreator;
    if (creator is DebugCreator) {
      return creator.element;
    }
    return null;
  }

  /// Walks from [start] up toward [flexElement], returning the outermost user-authored
  /// widget inside that flex child slot so internal widgets (like `RichText` inside `Text`)
  /// resolve cleanly to the caller's `Text` line in `lib/`.
  static Element _outermostUserElementInSlot(
    Element start, {
    required Element? flexElement,
  }) {
    Element? bestUser = _isUserElement(start) ? start : null;
    Element fallback = start;
    start.visitAncestorElements((Element ancestor) {
      if (ancestor == flexElement) {
        return false;
      }
      fallback = ancestor;
      if (_isUserElement(ancestor)) {
        bestUser = ancestor;
      }
      return true;
    });
    return bestUser ?? fallback;
  }

  static Element? _nearestUserElement(
    Element start, {
    required Element? stopAt,
  }) {
    if (_isUserElement(start)) {
      return start;
    }
    Element? found;
    start.visitAncestorElements((Element ancestor) {
      if (ancestor == stopAt) {
        return false;
      }
      if (_isUserElement(ancestor)) {
        found = ancestor;
        return false;
      }
      return true;
    });
    return found ?? start;
  }

  static bool _isUserElement(Element element) {
    final SourceLocation? loc = _extractLocation(element);
    if (loc == null) {
      return false;
    }
    return !_isFrameworkPath(loc.file);
  }

  static bool _isFrameworkPath(String path) {
    return path.contains('/packages/flutter/') ||
        path.contains(r'\packages\flutter\') ||
        path.contains('/packages/flutter_test/') ||
        path.contains(r'\packages\flutter_test\') ||
        path.startsWith('package:flutter/') ||
        path.startsWith('package:flutter_test/') ||
        path.startsWith('dart:');
  }

  /// Extracts the user-code [SourceLocation] for [element] via widget creation tracking.
  static SourceLocation? extractLocation(Element element) =>
      _extractLocation(element);

  static SourceLocation? _extractLocation(Element element) {
    if (!WidgetInspectorService.instance.isWidgetCreationTracked()) {
      return null;
    }
    try {
      // WidgetInspectorService marks selection/JSON serialization @protected for
      // DevTools extensions; invoking on the singleton is the public non-mirrors
      // bridge to --track-widget-creation locations in widget tests.
      // ignore: invalid_use_of_protected_member
      WidgetInspectorService.instance.setSelection(element, _inspectorGroup);
      // ignore: invalid_use_of_protected_member
      final String jsonStr = WidgetInspectorService.instance.getSelectedWidget(
        null,
        _inspectorGroup,
      );
      final Object? decoded = jsonDecode(jsonStr);
      if (decoded is! Map<String, Object?>) {
        return null;
      }
      final Object? rawLoc = decoded['creationLocation'];
      if (rawLoc is! Map<String, Object?>) {
        return null;
      }
      final String? file = rawLoc['file'] as String?;
      final int? line = (rawLoc['line'] as num?)?.toInt();
      final int? column = (rawLoc['column'] as num?)?.toInt();
      final String? name = rawLoc['name'] as String?;
      if (file == null || line == null || column == null) {
        return null;
      }
      if (_isFrameworkPath(file)) {
        return null;
      }
      return SourceLocation(
        file: _shortenFilePath(file),
        line: line,
        column: column,
        widgetName: name,
      );
    } on Object {
      return null;
    } finally {
      // ignore: invalid_use_of_protected_member
      WidgetInspectorService.instance.disposeGroup(_inspectorGroup);
    }
  }

  static String _shortenFilePath(String rawUri) {
    String clean = rawUri;
    if (clean.startsWith('file://')) {
      clean = Uri.parse(clean).toFilePath();
    }
    clean = clean.replaceAll(r'\', '/');
    for (final String marker in <String>['/lib/', '/test/', '/example/']) {
      final int idx = clean.lastIndexOf(marker);
      if (idx >= 0) {
        return clean.substring(idx + 1);
      }
    }
    return clean;
  }

  static String _describeWidget(Widget widget) {
    if (widget is Text) {
      final String text = widget.data ?? widget.textSpan?.toPlainText() ?? '';
      return 'Text("${_truncate(text, 24)}")';
    }
    if (widget is RichText) {
      return 'RichText("${_truncate(widget.text.toPlainText(), 24)}")';
    }
    return widget.runtimeType.toString();
  }

  static String _truncate(String input, int maxChars) {
    final String singleLine = input.replaceAll('\n', ' ').trim();
    if (singleLine.length <= maxChars) {
      return singleLine;
    }
    return '${singleLine.substring(0, maxChars - 1)}…';
  }
}

class _RawChildEntry {
  const _RawChildEntry({
    required this.index,
    required this.description,
    required this.location,
    required this.mainExtent,
    required this.crossExtent,
    required this.flex,
  });

  final int index;
  final String description;
  final SourceLocation? location;
  final double mainExtent;
  final double crossExtent;
  final int flex;
}
