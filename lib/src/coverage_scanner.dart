/// Metadata for a concrete Flutter `Widget` class discovered in `lib/`.
class WidgetDeclaration {
  /// Creates a discovered widget declaration record.
  const WidgetDeclaration({
    required this.name,
    required this.file,
    required this.line,
    required this.superclass,
    this.isIgnoredByComment = false,
    this.ignoreReason,
    this.libraryFiles = const <String>{},
  });

  /// Unqualified Dart class name (for example, `'AgendaScreen'` or `'_EmptyState'`).
  final String name;

  /// Normalized workspace-relative path using forward slashes (for example, `'lib/ui/agenda_screen.dart'`).
  final String file;

  /// 1-based line number of the `class` declaration.
  final int line;

  /// Unqualified superclass name (for example, `'StatelessWidget'`).
  final String superclass;

  /// Whether this widget was overridden via `// overflow_test: ignore` or `// overflow_test: ignore_file`.
  final bool isIgnoredByComment;

  /// Optional reason supplied with `// overflow_test: ignore: <reason>`.
  final String? ignoreReason;

  /// All files belonging to the same Dart library (main file + `part` files).
  final Set<String> libraryFiles;

  /// Whether this widget is library-private (`_Foo`).
  bool get isPrivate => name.startsWith('_');

  /// Compact `path:line` coordinate for AI/editor navigation.
  String get shortCoordinate => '$file:$line';

  /// Unique key disambiguating private widgets across files (`'lib/foo.dart::_Bar'`).
  String get qualifiedKey => '$file::$name';

  @override
  String toString() => '$name ($shortCoordinate)';
}

/// Pure-Dart static scanner that discovers concrete Flutter `Widget` subclasses
/// and `// overflow_test: ignore` directives without external `analyzer` dependencies.
class WidgetCoverageScanner {
  WidgetCoverageScanner._();

  /// Built-in Flutter and popular state-management widget base classes.
  static const Set<String> defaultWidgetBaseClasses = <String>{
    'Widget',
    'StatelessWidget',
    'StatefulWidget',
    'RenderObjectWidget',
    'LeafRenderObjectWidget',
    'SingleChildRenderObjectWidget',
    'MultiChildRenderObjectWidget',
    'SliverWithKeepAliveWidget',
    'ConsumerWidget',
    'ConsumerStatefulWidget',
    'HookWidget',
    'HookConsumerWidget',
    'StatefulHookWidget',
    'StatefulHookConsumerWidget',
    'GetView',
    'GetWidget',
  };

  /// Non-visual data/config widget base classes excluded from layout coverage.
  static const Set<String> excludedBaseClasses = <String>{
    'InheritedWidget',
    'InheritedNotifier',
    'InheritedModel',
    'InheritedTheme',
    'ParentDataWidget',
    'ProxyWidget',
  };

  static final RegExp _ignoreFileRegex = RegExp(
    r'^\s*//\s*overflow_test\s*:\s*ignore_file(?:\s*[:(]\s*(.+?)\)?)?\s*$',
  );

  static final RegExp _ignoreClassRegex = RegExp(
    r'^\s*//\s*overflow_test\s*:\s*ignore(?:\s*[:(]\s*(.+?)\)?)?\s*$',
  );

  static final RegExp _partDirectiveRegex = RegExp(
    r'''^\s*part\s+['"]([^'"]+)['"]\s*;''',
    multiLine: true,
  );

  static final RegExp _classDeclRegex = RegExp(
    r'\b((?:(?:abstract|base|final|interface|sealed|mixin)\s+)*)class\s+([A-Za-z_$][A-Za-z0-9_$]*)(?:\s*<[^{};]*>)?\s+extends\s+(?:[A-Za-z_$][A-Za-z0-9_$]*\.)?([A-Za-z_$][A-Za-z0-9_$]*)',
  );

  /// Scans a map of `{normalizedRelativePath: sourceCode}` and returns all
  /// concrete widget declarations sorted by file path and line number.
  static List<WidgetDeclaration> scanSources(
    Map<String, String> files, {
    bool includePrivateWidgets = true,
    List<String> ignorePaths = const <String>[],
    Set<String> extraWidgetBaseClasses = const <String>{},
  }) {
    final Set<String> widgetBases = <String>{
      ...defaultWidgetBaseClasses,
      ...extraWidgetBaseClasses,
    };

    final List<_RawClassDecl> allDecls = <_RawClassDecl>[];
    final Map<String, Set<String>> libraryGroups = <String, Set<String>>{};

    for (final MapEntry<String, String> entry in files.entries) {
      final String path = normalizePath(entry.key);
      if (matchesAnyGlob(path, ignorePaths)) {
        continue;
      }
      final String source = entry.value;
      final List<String> lines = source.split('\n');
      final _IgnoreDirective? fileIgnore = _findFileIgnoreDirective(lines);
      final String stripped = stripCommentsAndStrings(source);

      // Track `part 'foo.dart';` links so private widgets in part files
      // belong to the same library group as their parent library.
      for (final RegExpMatch partMatch
          in _partDirectiveRegex.allMatches(source)) {
        final String? relPart = partMatch.group(1);
        if (relPart != null) {
          final String resolvedPart = _resolveRelativePath(path, relPart);
          final Set<String> group = libraryGroups.putIfAbsent(
            path,
            () => <String>{path},
          );
          group.add(resolvedPart);
          libraryGroups[resolvedPart] = group;
        }
      }

      for (final RegExpMatch match in _classDeclRegex.allMatches(stripped)) {
        final String modifiers = match.group(1) ?? '';
        final String className = match.group(2)!;
        final String superclass = match.group(3)!;
        final bool isAbstract =
            modifiers.contains('abstract') || modifiers.contains('sealed');

        final int lineNumber = _lineNumberAtOffset(stripped, match.start);
        final _IgnoreDirective? classIgnore =
            fileIgnore ?? _findClassIgnoreDirective(lines, lineNumber);

        allDecls.add(
          _RawClassDecl(
            name: className,
            file: path,
            line: lineNumber,
            superclass: superclass,
            isAbstract: isAbstract,
            isIgnoredByComment: classIgnore != null,
            ignoreReason: classIgnore?.reason,
          ),
        );
      }
    }

    // Build superclass lookup across all scanned classes for transitive resolution.
    final Map<String, String> superclassByQualified = <String, String>{};
    final Map<String, String> superclassByName = <String, String>{};
    for (final _RawClassDecl decl in allDecls) {
      superclassByQualified['${decl.file}::${decl.name}'] = decl.superclass;
      superclassByName.putIfAbsent(decl.name, () => decl.superclass);
    }

    final List<WidgetDeclaration> widgets = <WidgetDeclaration>[];
    for (final _RawClassDecl decl in allDecls) {
      if (decl.isAbstract) {
        continue;
      }
      if (!includePrivateWidgets && decl.name.startsWith('_')) {
        continue;
      }
      if (!_isWidgetSubclass(
        decl: decl,
        widgetBases: widgetBases,
        superclassByQualified: superclassByQualified,
        superclassByName: superclassByName,
      )) {
        continue;
      }
      final Set<String> libFiles =
          libraryGroups[decl.file] ?? <String>{decl.file};
      widgets.add(
        WidgetDeclaration(
          name: decl.name,
          file: decl.file,
          line: decl.line,
          superclass: decl.superclass,
          isIgnoredByComment: decl.isIgnoredByComment,
          ignoreReason: decl.ignoreReason,
          libraryFiles: Set<String>.unmodifiable(libFiles),
        ),
      );
    }

    widgets.sort((WidgetDeclaration a, WidgetDeclaration b) {
      final int fileCmp = a.file.compareTo(b.file);
      if (fileCmp != 0) {
        return fileCmp;
      }
      return a.line.compareTo(b.line);
    });
    return widgets;
  }

  static bool _isWidgetSubclass({
    required _RawClassDecl decl,
    required Set<String> widgetBases,
    required Map<String, String> superclassByQualified,
    required Map<String, String> superclassByName,
  }) {
    String? current = decl.superclass;
    final Set<String> visited = <String>{decl.name};
    while (current != null) {
      if (excludedBaseClasses.contains(current)) {
        return false;
      }
      if (widgetBases.contains(current)) {
        return true;
      }
      if (!visited.add(current)) {
        return false;
      }
      current = superclassByQualified['${decl.file}::$current'] ??
          superclassByName[current];
    }
    return false;
  }

  static _IgnoreDirective? _findFileIgnoreDirective(List<String> lines) {
    for (final String line in lines) {
      final RegExpMatch? match = _ignoreFileRegex.firstMatch(line);
      if (match != null) {
        return _IgnoreDirective(_cleanReason(match.group(1)));
      }
    }
    return null;
  }

  /// Inspects comment/annotation lines immediately preceding [classLineNumber] (1-based)
  /// for a `// overflow_test: ignore` directive.
  static _IgnoreDirective? _findClassIgnoreDirective(
    List<String> lines,
    int classLineNumber,
  ) {
    // Walk upwards from the line above the `class` keyword through comments,
    // doc comments, blank lines between comments, and metadata annotations (`@immutable`).
    int idx = classLineNumber - 2;
    while (idx >= 0) {
      final String trimmed = lines[idx].trim();
      if (trimmed.isEmpty) {
        idx--;
        continue;
      }
      final RegExpMatch? match = _ignoreClassRegex.firstMatch(trimmed);
      if (match != null) {
        return _IgnoreDirective(_cleanReason(match.group(1)));
      }
      if (trimmed.startsWith('//') ||
          trimmed.startsWith('@') ||
          trimmed.startsWith('*') ||
          trimmed.startsWith('/*') ||
          trimmed.endsWith('*/')) {
        idx--;
        continue;
      }
      break;
    }
    return null;
  }

  static String? _cleanReason(String? raw) {
    if (raw == null) {
      return null;
    }
    String cleaned = raw.trim();
    if (cleaned.startsWith('reason:')) {
      cleaned = cleaned.substring('reason:'.length).trim();
    }
    if ((cleaned.startsWith('"') && cleaned.endsWith('"')) ||
        (cleaned.startsWith("'") && cleaned.endsWith("'"))) {
      if (cleaned.length >= 2) {
        cleaned = cleaned.substring(1, cleaned.length - 1).trim();
      }
    }
    return cleaned.isEmpty ? null : cleaned;
  }

  static int _lineNumberAtOffset(String text, int offset) {
    int line = 1;
    for (int i = 0; i < offset && i < text.length; i++) {
      if (text.codeUnitAt(i) == 0x0A) {
        line++;
      }
    }
    return line;
  }

  /// Replaces Dart comments and string literals with spaces while preserving
  /// all newline characters so line numbers remain identical to [source].
  static String stripCommentsAndStrings(String source) {
    final StringBuffer out = StringBuffer();
    final int len = source.length;
    int i = 0;

    while (i < len) {
      final int ch = source.codeUnitAt(i);
      final int next = i + 1 < len ? source.codeUnitAt(i + 1) : -1;

      // Single-line comment `// ...`
      if (ch == 0x2F && next == 0x2F) {
        out.write('  ');
        i += 2;
        while (i < len && source.codeUnitAt(i) != 0x0A) {
          out.write(' ');
          i++;
        }
        continue;
      }

      // Block comment `/* ... */` (supports Dart nesting)
      if (ch == 0x2F && next == 0x2A) {
        int depth = 1;
        out.write('  ');
        i += 2;
        while (i < len && depth > 0) {
          final int c = source.codeUnitAt(i);
          final int n = i + 1 < len ? source.codeUnitAt(i + 1) : -1;
          if (c == 0x2F && n == 0x2A) {
            depth++;
            out.write('  ');
            i += 2;
          } else if (c == 0x2A && n == 0x2F) {
            depth--;
            out.write('  ');
            i += 2;
          } else if (c == 0x0A) {
            out.write('\n');
            i++;
          } else {
            out.write(' ');
            i++;
          }
        }
        continue;
      }

      // Raw string `r'...'`, `r"..."`, `r'''...'''`, `r"""..."""`
      if (ch == 0x72 && (next == 0x27 || next == 0x22)) {
        out.write(' ');
        i++;
        i = _consumeString(source, i, out, isRaw: true);
        continue;
      }

      // Regular or triple-quoted string `'...'` or `"..."`
      if (ch == 0x27 || ch == 0x22) {
        i = _consumeString(source, i, out, isRaw: false);
        continue;
      }

      out.writeCharCode(ch);
      i++;
    }

    return out.toString();
  }

  static int _consumeString(
    String source,
    int start,
    StringBuffer out, {
    required bool isRaw,
  }) {
    final int len = source.length;
    final int quote = source.codeUnitAt(start);
    final bool isTriple = start + 2 < len &&
        source.codeUnitAt(start + 1) == quote &&
        source.codeUnitAt(start + 2) == quote;

    if (isTriple) {
      out.write('   ');
      int i = start + 3;
      while (i < len) {
        final int c = source.codeUnitAt(i);
        if (!isRaw && c == 0x5C && i + 1 < len) {
          out.write(' ');
          out.write(source.codeUnitAt(i + 1) == 0x0A ? '\n' : ' ');
          i += 2;
          continue;
        }
        if (c == quote &&
            i + 2 < len &&
            source.codeUnitAt(i + 1) == quote &&
            source.codeUnitAt(i + 2) == quote) {
          out.write('   ');
          return i + 3;
        }
        out.write(c == 0x0A ? '\n' : ' ');
        i++;
      }
      return len;
    }

    out.write(' ');
    int i = start + 1;
    while (i < len) {
      final int c = source.codeUnitAt(i);
      if (!isRaw && c == 0x5C && i + 1 < len) {
        out.write(' ');
        out.write(source.codeUnitAt(i + 1) == 0x0A ? '\n' : ' ');
        i += 2;
        continue;
      }
      if (c == quote) {
        out.write(' ');
        return i + 1;
      }
      if (c == 0x0A) {
        out.write('\n');
        return i + 1;
      }
      out.write(' ');
      i++;
    }
    return len;
  }

  /// Normalizes a file path to forward slashes without a leading `./`.
  static String normalizePath(String rawPath) {
    String clean = rawPath.replaceAll(r'\', '/');
    while (clean.startsWith('./')) {
      clean = clean.substring(2);
    }
    return clean;
  }

  static String _resolveRelativePath(String baseFile, String relativeTarget) {
    final List<String> parts = normalizePath(baseFile).split('/');
    if (parts.isNotEmpty) {
      parts.removeLast();
    }
    for (final String seg in normalizePath(relativeTarget).split('/')) {
      if (seg.isEmpty || seg == '.') {
        continue;
      }
      if (seg == '..') {
        if (parts.isNotEmpty) {
          parts.removeLast();
        }
      } else {
        parts.add(seg);
      }
    }
    return parts.join('/');
  }

  /// Returns `true` if [path] matches any glob pattern in [patterns].
  ///
  /// Supports `**` (any directory depth), `*` (single segment wildcard), and `?`.
  static bool matchesAnyGlob(String path, List<String> patterns) {
    if (patterns.isEmpty) {
      return false;
    }
    final String normalized = normalizePath(path);
    for (final String pattern in patterns) {
      if (_globToRegExp(normalizePath(pattern)).hasMatch(normalized)) {
        return true;
      }
    }
    return false;
  }

  static RegExp _globToRegExp(String glob) {
    final StringBuffer regex = StringBuffer('^');
    int i = 0;
    while (i < glob.length) {
      final String ch = glob[i];
      if (ch == '*') {
        if (i + 1 < glob.length && glob[i + 1] == '*') {
          // Consume optional trailing `/` after `**` so `lib/**/foo.dart` matches `lib/foo.dart`.
          if (i + 2 < glob.length && glob[i + 2] == '/') {
            regex.write('(?:.*/)?');
            i += 3;
          } else {
            regex.write('.*');
            i += 2;
          }
        } else {
          regex.write('[^/]*');
          i++;
        }
      } else if (ch == '?') {
        regex.write('[^/]');
        i++;
      } else if (r'\.+^$()[]{}|'.contains(ch)) {
        regex.write('\\$ch');
        i++;
      } else {
        regex.write(ch);
        i++;
      }
    }
    regex.write(r'$');
    return RegExp(regex.toString());
  }
}

class _RawClassDecl {
  const _RawClassDecl({
    required this.name,
    required this.file,
    required this.line,
    required this.superclass,
    required this.isAbstract,
    required this.isIgnoredByComment,
    required this.ignoreReason,
  });

  final String name;
  final String file;
  final int line;
  final String superclass;
  final bool isAbstract;
  final bool isIgnoredByComment;
  final String? ignoreReason;
}

class _IgnoreDirective {
  const _IgnoreDirective(this.reason);

  final String? reason;
}
