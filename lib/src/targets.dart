import 'dart:ui';

/// A single screen size and pixel density configuration to exercise in a layout sweep.
class ViewportTarget {
  /// Creates a viewport target with a human-readable [label] and logical [size].
  const ViewportTarget({
    required this.label,
    required this.size,
    this.devicePixelRatio = 1.0,
  });

  /// Short name shown in failure diagnostics, such as `'Pixel 7 Pro'` or `'320x568'`.
  final String label;

  /// Logical viewport dimensions in device-independent pixels (`dp`).
  final Size size;

  /// Device pixel ratio applied alongside [size] on the test view.
  final double devicePixelRatio;

  /// Physical size passed to `TestFlutterView.physicalSize`.
  Size get physicalSize => size * devicePixelRatio;

  @override
  String toString() => '$label (${size.width.toInt()}x${size.height.toInt()})';
}

/// Collection of [viewports] and accessibility [textScales] swept during a test.
class LayoutTargets {
  /// Creates a target matrix of [viewports] crossed with [textScales].
  const LayoutTargets({
    required this.viewports,
    this.textScales = const <double>[1.0, 1.35],
  });

  /// Creates targets from raw logical [sizes] and optional [textScales].
  factory LayoutTargets.fromSizes(
    List<Size> sizes, {
    List<double> textScales = const <double>[1.0, 1.35],
  }) {
    return LayoutTargets(
      viewports: <ViewportTarget>[
        for (final Size size in sizes)
          ViewportTarget(
            label: '${size.width.toInt()}x${size.height.toInt()}',
            size: size,
          ),
      ],
      textScales: textScales,
    );
  }

  /// Portrait phone presets (small 320px SE, standard 375px, and 412px Pixel).
  ///
  /// Ideal default for mobile-only apps that should not fail on desktop widths.
  static const LayoutTargets mobilePortrait = LayoutTargets(
    viewports: <ViewportTarget>[
      ViewportTarget(label: 'Small Phone', size: Size(320, 568)),
      ViewportTarget(label: 'Standard Phone', size: Size(375, 812)),
      ViewportTarget(label: 'Large Phone', size: Size(412, 892)),
    ],
  );

  /// Portrait and landscape phone presets for mobile apps supporting rotation.
  static const LayoutTargets mobileAll = LayoutTargets(
    viewports: <ViewportTarget>[
      ViewportTarget(label: 'Small Phone', size: Size(320, 568)),
      ViewportTarget(label: 'Small Landscape', size: Size(568, 320)),
      ViewportTarget(label: 'Large Phone', size: Size(412, 892)),
      ViewportTarget(label: 'Large Landscape', size: Size(892, 412)),
    ],
  );

  /// Cross-platform presets spanning narrow phones, split-screen panes, tablets, and desktop.
  static const LayoutTargets responsiveApp = LayoutTargets(
    viewports: <ViewportTarget>[
      ViewportTarget(label: 'Small Phone', size: Size(320, 568)),
      ViewportTarget(label: 'Narrow Split-Pane', size: Size(360, 700)),
      ViewportTarget(label: 'Large Phone', size: Size(412, 892)),
      ViewportTarget(label: 'Tablet', size: Size(768, 1024)),
      ViewportTarget(label: 'Desktop', size: Size(1440, 900)),
    ],
  );

  /// Ordered list of viewports tested from narrowest/most constrained to largest.
  final List<ViewportTarget> viewports;

  /// Linear accessibility text scale factors applied to each viewport.
  final List<double> textScales;

  /// Returns a copy of these targets with overridden [scales].
  LayoutTargets withTextScales(List<double> scales) {
    return LayoutTargets(viewports: viewports, textScales: scales);
  }
}
