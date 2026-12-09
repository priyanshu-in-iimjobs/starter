// Branch analysis for the sanity plugin.
//
// Compares the current branch (including uncommitted work) with its merge base
// on the base branch and reports what a tester needs to know: which screens and
// features changed, which shared widgets other features depend on were touched,
// new routes and deep links, UI copy, flavor/platform gates, and the ValueKey
// situation (keys added, keys that break the naming convention, interactive
// widgets that have no key).
//
// Usage (run from anywhere inside the Flutter repo):
//   dart branch_analysis.dart [--base origin/master] [--out <dir>]
//
// Prints a Markdown summary to stdout and, with --out, writes analysis.json.
// Read-only: never modifies the repo or fetches from the remote.

import 'dart:convert';
import 'dart:io';

// ---------------------------------------------------------------------------
// Configuration
// ---------------------------------------------------------------------------

/// Generated or tool-owned files: never part of what a tester looks at.
final _generated = RegExp(
    r'(\.g\.dart|\.freezed\.dart|\.config\.dart|\.gr\.dart|\.mocks\.dart|\.gen\.dart)$');
final _generatedDirs = ['lib/src/core/gen/'];

/// Flutter widgets a user can tap, type into or toggle.
const _flutterInteractive = [
  'ElevatedButton', 'TextButton', 'OutlinedButton', 'FilledButton',
  'IconButton', 'FloatingActionButton', 'InkWell', 'InkResponse',
  'GestureDetector', 'TextField', 'TextFormField', 'Checkbox', 'Switch',
  'Radio', 'RadioListTile', 'CheckboxListTile', 'SwitchListTile',
  'DropdownButton', 'DropdownButtonFormField', 'PopupMenuButton', 'ListTile',
  'ActionChip', 'FilterChip', 'ChoiceChip', 'InputChip', 'Slider',
  'CupertinoButton', 'CupertinoSwitch', 'BackButton', 'CloseButton',
];

/// Keys that exist for widget state (AnimatedSwitcher etc.), not automation.
const _genericKeyNames = {
  'loading', 'loaded', 'error', 'empty', 'list', 'tabs', 'content', 'data',
  'success', 'failure', 'idle', 'initial', 'body', 'child', 'item', 'row',
  'header', 'footer', 'no-matches', 'nomatches',
};

/// Convention: camelCase letters only, optional `_$index` / `_${expr}` suffix.
final _keyConvention =
    RegExp(r'^[a-z][a-zA-Z]+(_\$(\{[^}]+\}|[A-Za-z_][A-Za-z0-9_]*))?$');

final _keyLiteral = RegExp(
    r'''\b(?:Value)?Key(?:<\w+>)?\(\s*(?:const\s+)?(['"])((?:(?!\1).)*)\1\s*\)''');

// ---------------------------------------------------------------------------
// Entry point
// ---------------------------------------------------------------------------

Future<void> main(List<String> args) async {
  final opts = _parseArgs(args);
  final repo = await _gitOut(['rev-parse', '--show-toplevel'], Directory.current.path)
      .then((s) => s.trim())
      .catchError((_) => '');
  if (repo.isEmpty) {
    _fail('Not inside a git repository. Run this from the Flutter app repo.');
  }
  if (!File('$repo/pubspec.yaml').existsSync()) {
    _fail('No pubspec.yaml at $repo: this does not look like the Flutter app repo.');
  }

  final base = opts['base'] ?? await _defaultBase(repo);
  final mergeBase = (await _git(['merge-base', base, 'HEAD'], repo)).trim();
  final head = (await _git(['rev-parse', 'HEAD'], repo)).trim();
  final branch = (await _git(['rev-parse', '--abbrev-ref', 'HEAD'], repo)).trim();
  final dirty = (await _git(['status', '--porcelain', '--', 'lib'], repo)).trim().isNotEmpty;

  // Changed files: merge base -> working tree, plus untracked files.
  final nameStatus = await _git(
      ['diff', '--name-status', '--no-renames', mergeBase, '--', 'lib', 'docs', 'product'], repo);
  final files = <String, String>{}; // path -> A/M/D
  for (final line in LineSplitter.split(nameStatus)) {
    final parts = line.split('\t');
    if (parts.length >= 2) files[parts[1]] = parts[0].substring(0, 1);
  }
  final untracked = await _git(
      ['ls-files', '--others', '--exclude-standard', '--', 'lib', 'docs', 'product'], repo);
  final untrackedSet = <String>{};
  for (final p in LineSplitter.split(untracked)) {
    if (p.isNotEmpty) {
      files[p] = 'A';
      untrackedSet.add(p);
    }
  }

  final dartFiles = files.keys
      .where((p) => p.startsWith('lib/') && p.endsWith('.dart') && !_isGenerated(p))
      .toList()
    ..sort();
  final docFiles = files.keys
      .where((p) => !p.startsWith('lib/') && p.endsWith('.md'))
      .toList()
    ..sort();

  // Added lines (new-file line numbers) per Dart file.
  final added = <String, Map<int, String>>{};
  final counts = <String, List<int>>{};
  for (final path in dartFiles) {
    if (files[path] == 'D') {
      counts[path] = [0, 0];
      continue;
    }
    if (untrackedSet.contains(path)) {
      final lines = File('$repo/$path').readAsLinesSync();
      added[path] = {for (var i = 0; i < lines.length; i++) i + 1: lines[i]};
      counts[path] = [lines.length, 0];
      continue;
    }
    final diff = await _git(['diff', '-U0', mergeBase, '--', path], repo);
    final parsed = _parseUnifiedDiff(diff);
    added[path] = parsed.added;
    counts[path] = [parsed.added.length, parsed.removed];
  }

  // ----- Classification -----
  final featureFolders = <String, Map<String, int>>{}; // folder -> {A: n, M: n, D: n}
  final shared = <String>[];
  final routing = <String>[];
  final brandEntry = <String>[];
  final otherChanged = <String>[];
  for (final p in dartFiles) {
    final m = RegExp(r'^lib/src/features/([^/]+)/').firstMatch(p);
    if (m != null) {
      final f = featureFolders.putIfAbsent(m.group(1)!, () => {'A': 0, 'M': 0, 'D': 0});
      f[files[p]!] = (f[files[p]!] ?? 0) + 1;
    } else if (p.startsWith('lib/src/core/routing/')) {
      routing.add(p);
    } else if (RegExp(r'^lib/main_\w+\.dart$').hasMatch(p) || p == 'lib/app_bootstrap.dart') {
      brandEntry.add(p);
    } else if (p.startsWith('lib/src/core/') || p.startsWith('lib/src/viewUtils/') ||
        p.startsWith('lib/src/helperutils/') || p.startsWith('lib/app/')) {
      shared.add(p);
    } else {
      otherChanged.add(p);
    }
  }
  final newFeatures = featureFolders.entries
      .where((e) => e.value['M'] == 0 && e.value['D'] == 0)
      .map((e) => e.key)
      .toList();
  final modifiedFeatures =
      featureFolders.keys.where((k) => !newFeatures.contains(k)).toList();

  // ----- Routes, deep links, gates, copy -----
  final routes = <Map<String, Object>>[];
  final deepLinks = <Map<String, Object>>[];
  final gates = <Map<String, Object>>[];
  final copy = <Map<String, Object>>[];
  final routeDecl = RegExp(r'''static\s+const\s+String\s+(\w+)\s*=\s*['"]([^'"]+)['"]''');
  final gateHint = RegExp(
      r'(Flavor\.is\w+|Platform\.is\w+|\w*Gate\.\w+|RemoteConfig\w*|isAvailable|experiment\w*|abTest\w*|AppConfig\.\w+)');
  final copyLiteral = RegExp(r'''(['"])((?:(?!\1).){3,}?)\1''');
  final uiFile = RegExp(r'(presentation|widgets?|screen|view|sheet|dialog|page)');

  for (final entry in added.entries) {
    final path = entry.key;
    for (final line in entry.value.entries) {
      final text = line.value;
      final trimmed = text.trim();
      if (_isComment(trimmed) || trimmed.startsWith('import ') || trimmed.startsWith('export ')) {
        continue;
      }
      if (path.endsWith('routes_name.dart')) {
        final m = routeDecl.firstMatch(text);
        if (m != null) routes.add({'name': m.group(1)!, 'value': m.group(2)!, 'at': '$path:${line.key}'});
      }
      if (path.contains('deeplink') || text.contains('deep_link_value') ||
          text.contains('PendingDeepLinkTarget.')) {
        deepLinks.add({'line': trimmed, 'at': '$path:${line.key}'});
      }
      for (final g in gateHint.allMatches(text)) {
        gates.add({'hint': g.group(0)!, 'line': trimmed, 'at': '$path:${line.key}'});
        break;
      }
      if (path.endsWith('strings.dart') || uiFile.hasMatch(path)) {
        for (final c in copyLiteral.allMatches(text)) {
          final s = c.group(2)!;
          if (_looksLikeCopy(s, text)) {
            copy.add({'text': s, 'at': '$path:${line.key}'});
          }
        }
      }
    }
  }

  // ----- Keys -----
  final keysAdded = <Map<String, Object>>[];
  final keyProblems = <Map<String, Object>>[];
  for (final entry in added.entries) {
    for (final line in entry.value.entries) {
      if (_isComment(line.value.trim())) continue;
      for (final m in _keyLiteral.allMatches(line.value)) {
        final key = m.group(2)!;
        final at = '${entry.key}:${line.key}';
        keysAdded.add({'key': key, 'at': at});
        final problems = <String>[];
        if (_genericKeyNames.contains(key.toLowerCase().replaceAll(RegExp(r'[_\-]?\$.*$'), ''))) {
          problems.add('generic name - reads as a widget-state key, not an automation key');
        }
        if (!_keyConvention.hasMatch(key)) {
          if (key.contains('-')) problems.add('uses "-" - use camelCase with an optional _\$index suffix');
          if (key.contains(' ')) problems.add('contains a space');
          if (RegExp(r'\d').hasMatch(key.replaceAll(RegExp(r'_\$.*$'), ''))) {
            problems.add('contains a digit - the automation BasePage builds list keys by replacing "0", so only the _\$index suffix may hold a number');
          }
          if (RegExp(r'^[A-Z]').hasMatch(key)) problems.add('starts with a capital - use camelCase');
          if (problems.isEmpty) problems.add('does not match <screen><Element><Type> camelCase');
        }
        if (problems.isNotEmpty) keyProblems.add({'key': key, 'at': at, 'problems': problems});
      }
    }
  }
  // Duplicates across lib/ for every literal key added on this branch.
  final duplicateKeys = <Map<String, Object>>[];
  final libKeyUses = await _allKeyUses(repo);
  for (final k in keysAdded.map((e) => e['key'] as String).toSet()) {
    final uses = libKeyUses[k] ?? const <String>[];
    if (uses.length > 1 && !k.contains(r'$')) {
      duplicateKeys.add({'key': k, 'usedAt': uses});
    }
  }

  // ----- Interactive widgets without a key -----
  final kitInteractive = _kitInteractiveWidgets(repo);
  final interactiveNames = {..._flutterInteractive, ...kitInteractive.keys};
  final declaredIn = <String, String>{};
  kitInteractive.forEach((name, file) => declaredIn[name] = file);
  final callPattern = RegExp(r'\b(' + interactiveNames.join('|') + r')(\.\w+)?\(');
  final missingKeys = <Map<String, Object>>[];
  var interactiveTotal = 0;
  for (final entry in added.entries) {
    final path = entry.key;
    if (files[path] == 'D') continue;
    final source = File('$repo/$path').existsSync() ? File('$repo/$path').readAsStringSync() : '';
    if (source.isEmpty) continue;
    final lineStarts = _lineStarts(source);
    for (final line in entry.value.entries) {
      final text = line.value;
      if (_isComment(text.trim())) continue;
      for (final m in callPattern.allMatches(text)) {
        final name = m.group(1)!;
        if (declaredIn[name] == path) continue; // the component's own declaration
        if (RegExp(r'(class|extends|implements|with|new)\s+$').hasMatch(text.substring(0, m.start))) continue;
        if (text.substring(m.end).trimLeft().startsWith('{') &&
            RegExp(r'^\s*(const\s+)?$').hasMatch(text.substring(0, m.start))) {
          continue; // constructor declaration `const Foo({`
        }
        if (line.key - 1 >= lineStarts.length) continue;
        final offset = lineStarts[line.key - 1] + m.end - 1; // position of '('
        final scan = _scanCall(source, offset);
        // A widget only needs a key when the user can act on it: text inputs
        // always, everything else only when a callback is actually passed.
        final isInput = _textInputs.contains(name) || name.contains('TextField');
        if (!isInput && !scan.hasCallback) continue;
        interactiveTotal++;
        if (scan.key == _Key.missing) {
          missingKeys.add({'widget': '$name${m.group(2) ?? ''}', 'at': '$path:${line.key}', 'line': text.trim()});
        }
      }
    }
  }

  // ----- Impact of shared changes on other features -----
  final impact = <Map<String, Object>>[];
  final impactLowSignal = <Map<String, Object>>[];
  final ownFeatures = featureFolders.keys.toSet();
  final candidates = [...shared, ...modifiedFeatures.expand((f) =>
      dartFiles.where((p) => p.startsWith('lib/src/features/$f/') && files[p] == 'M'))];
  for (final path in candidates) {
    if (!File('$repo/$path').existsSync()) continue;
    final classes = RegExp(r'^(?:abstract\s+|sealed\s+|final\s+|base\s+)*class\s+([A-Z]\w*)', multiLine: true)
        .allMatches(File('$repo/$path').readAsStringSync())
        .map((m) => m.group(1)!)
        .toSet();
    if (classes.isEmpty) continue;
    final usedBy = await _featuresUsing(repo, classes, path, exclude: newFeatures.toSet());
    if (usedBy.isEmpty) continue;
    final entry = {
      'changedFile': path,
      'classes': classes.toList()..sort(),
      'linesAdded': counts[path]?[0] ?? 0,
      'linesRemoved': counts[path]?[1] ?? 0,
      // Nothing removed: existing behaviour is less likely to have moved.
      'additiveOnly': (counts[path]?[1] ?? 0) == 0,
      'usedByFeatures': usedBy,
    };
    // Config, constants, tokens and DI registries are imported everywhere, so
    // "used by 40 features" says nothing about risk. Kept apart for judgement.
    if (RegExp(r'^lib/src/core/(config|constants|di|gen)/|/tokens/|network_api_service\.dart$|/design\.dart$')
        .hasMatch(path)) {
      impactLowSignal.add({...entry, 'usedByFeatures': usedBy.length});
    } else {
      impact.add(entry);
    }
  }

  // ----- Docs that describe this feature -----
  final featureDocs = <String>[];
  final docsDir = Directory('$repo/docs/features');
  if (docsDir.existsSync()) {
    for (final f in docsDir.listSync().whereType<File>().where((f) => f.path.endsWith('.md'))) {
      final text = f.readAsStringSync();
      if (ownFeatures.any((folder) => text.contains('lib/src/features/$folder'))) {
        featureDocs.add(_rel(repo, f.path));
      }
    }
  }

  // ----- Release risks: things that must not merge, anywhere in lib/ -----
  final releaseRisks = await _releaseRisks(repo, mergeBase, dartFiles, untrackedSet, added);

  final result = {
    'tool': 'sanity/branch_analysis',
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'repo': repo,
    'branch': branch,
    'base': base,
    'mergeBase': mergeBase,
    'head': head,
    'uncommittedChanges': dirty,
    'summary': {
      'dartFilesChanged': dartFiles.length,
      'linesAdded': counts.values.fold<int>(0, (a, c) => a + c[0]),
      'linesRemoved': counts.values.fold<int>(0, (a, c) => a + c[1]),
    },
    'features': {'new': newFeatures, 'modified': modifiedFeatures},
    'files': [
      for (final p in dartFiles) {'path': p, 'status': files[p], 'added': counts[p]?[0] ?? 0, 'removed': counts[p]?[1] ?? 0}
    ],
    'sharedChanged': shared,
    'routingChanged': routing,
    'brandEntryChanged': brandEntry,
    'otherChanged': otherChanged,
    'releaseRisks': releaseRisks,
    'routesAdded': routes,
    'deepLinkLines': deepLinks,
    'gateHints': gates,
    'uiCopy': copy,
    'docsChanged': docFiles,
    'featureDocs': featureDocs,
    'keys': {
      'added': keysAdded,
      'conventionProblems': keyProblems,
      'duplicates': duplicateKeys,
      'interactiveWidgetsAdded': interactiveTotal,
      'interactiveWithoutKey': missingKeys,
    },
    'impact': impact,
    'impactLowSignal': impactLowSignal,
  };

  if (opts['out'] != null) {
    final dir = Directory(opts['out']!)..createSync(recursive: true);
    File('${dir.path}/analysis.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(result));
  }
  stdout.writeln(_markdown(result));
}

// ---------------------------------------------------------------------------
// Markdown summary
// ---------------------------------------------------------------------------

String _markdown(Map<String, Object?> r) {
  final b = StringBuffer();
  final s = r['summary'] as Map;
  final f = r['features'] as Map;
  final k = r['keys'] as Map;
  b.writeln('# Branch analysis: ${r['branch']}');
  b.writeln();
  b.writeln('- Base: `${r['base']}` (merge base `${(r['mergeBase'] as String).substring(0, 9)}`), head `${(r['head'] as String).substring(0, 9)}`'
      '${r['uncommittedChanges'] == true ? ' + uncommitted changes' : ''}');
  b.writeln('- ${s['dartFilesChanged']} Dart files changed, +${s['linesAdded']} / -${s['linesRemoved']} lines (generated files excluded)');
  b.writeln('- New feature folders: ${_list(f['new'])}');
  b.writeln('- Existing feature folders modified: ${_list(f['modified'])}');
  b.writeln('- Shared code changed: ${_list(r['sharedChanged'])}');
  b.writeln('- Routing changed: ${_list(r['routingChanged'])}');
  b.writeln('- Brand entry points changed: ${_list(r['brandEntryChanged'])}');
  b.writeln();
  _section(b, 'Release risks (must not merge; check each)', r['releaseRisks'] as List,
      (e) => '**${e['kind']}** at ${e['at']}: `${e['line']}`', cap: 40);
  _section(b, 'Routes added', r['routesAdded'] as List, (e) => '`${e['name']}` = `${e['value']}` (${e['at']})');
  _section(b, 'Deep link lines', r['deepLinkLines'] as List, (e) => '`${e['line']}` (${e['at']})', cap: 25);
  _section(b, 'Gate hints (flavor / platform / remote config)', r['gateHints'] as List,
      (e) => '`${e['hint']}`: `${e['line']}` (${e['at']})', cap: 25);
  _section(b, 'UI copy added', r['uiCopy'] as List, (e) => '"${e['text']}" (${e['at']})', cap: 80);
  _section(b, 'Docs changed on this branch', r['docsChanged'] as List, (e) => '$e');
  _section(b, 'Feature docs describing the changed folders', r['featureDocs'] as List, (e) => '$e');
  b.writeln('## Keys');
  b.writeln();
  b.writeln('- Interactive widgets added: ${k['interactiveWidgetsAdded']}, without a key: ${(k['interactiveWithoutKey'] as List).length}');
  b.writeln('- Keys added: ${(k['added'] as List).length}, breaking the convention: ${(k['conventionProblems'] as List).length}, duplicated in lib/: ${(k['duplicates'] as List).length}');
  b.writeln();
  _section(b, 'Interactive widgets without a key', k['interactiveWithoutKey'] as List,
      (e) => '`${e['widget']}` at ${e['at']}: `${e['line']}`', cap: 60);
  _section(b, 'Keys breaking the convention', k['conventionProblems'] as List,
      (e) => '`${e['key']}` (${e['at']}): ${(e['problems'] as List).join('; ')}');
  _section(b, 'Duplicate keys', k['duplicates'] as List,
      (e) => '`${e['key']}` used at ${(e['usedAt'] as List).join(', ')}');
  _section(b, 'Impact: changed shared code used by other features', r['impact'] as List,
      (e) => '${e['changedFile']} (+${e['linesAdded']}/-${e['linesRemoved']}${e['additiveOnly'] == true ? ', additive only' : ''}; '
          '${(e['classes'] as List).join(', ')}) -> ${(e['usedByFeatures'] as List).join(', ')}');
  _section(b, 'Low-signal shared changes (config / constants / tokens: used everywhere)', r['impactLowSignal'] as List,
      (e) => '${e['changedFile']} (+${e['linesAdded']}/-${e['linesRemoved']}${e['additiveOnly'] == true ? ', additive only' : ''}) '
          'referenced by ${e['usedByFeatures']} features');
  return b.toString();
}

void _section(StringBuffer b, String title, List items, String Function(dynamic) fmt, {int cap = 200}) {
  b.writeln('## $title');
  b.writeln();
  if (items.isEmpty) {
    b.writeln('_none_');
  } else {
    for (final e in items.take(cap)) {
      b.writeln('- ${fmt(e)}');
    }
    if (items.length > cap) b.writeln('- ... ${items.length - cap} more in analysis.json');
  }
  b.writeln();
}

String _list(Object? v) {
  final l = (v as List?) ?? const [];
  return l.isEmpty ? '_none_' : l.map((e) => '`$e`').join(', ');
}

// ---------------------------------------------------------------------------
// Key verdict: scan the call's argument list for `key:` at depth 1
// ---------------------------------------------------------------------------

enum _Key { direct, nested, missing }

class _CallScan {
  final _Key key;
  final bool hasCallback;
  _CallScan(this.key, this.hasCallback);
}

const _textInputs = {'TextField', 'TextFormField', 'DropdownButtonFormField'};
final _callbackArg = RegExp(r'on[A-Z]\w*\s*:');

/// Walks a call's argument list from its opening paren: is there a `key:`
/// argument (directly, or somewhere inside the subtree), and is any `onXxx:`
/// callback passed directly to this widget?
_CallScan _scanCall(String src, int openParen) {
  var depth = 0;
  var i = openParen;
  var sawNestedKey = false;
  var hasCallback = false;
  _Key? direct;
  final n = src.length;
  while (i < n) {
    final c = src[i];
    // Skip comments.
    if (c == '/' && i + 1 < n && src[i + 1] == '/') {
      while (i < n && src[i] != '\n') {
        i++;
      }
      continue;
    }
    if (c == '/' && i + 1 < n && src[i + 1] == '*') {
      final end = src.indexOf('*/', i + 2);
      i = end < 0 ? n : end + 2;
      continue;
    }
    // Skip string literals (including triple-quoted).
    if (c == "'" || c == '"') {
      final triple = i + 2 < n && src[i + 1] == c && src[i + 2] == c;
      final quote = triple ? c * 3 : c;
      var j = i + quote.length;
      while (j < n) {
        if (src[j] == r'\') {
          j += 2;
          continue;
        }
        if (src.startsWith(quote, j)) break;
        j++;
      }
      i = j + quote.length;
      continue;
    }
    if (c == '(' || c == '[' || c == '{') {
      depth++;
    } else if (c == ')' || c == ']' || c == '}') {
      depth--;
      if (depth == 0) break;
    } else if (depth >= 1 && (i == 0 || !RegExp(r'\w').hasMatch(src[i - 1]))) {
      if (src.startsWith('key:', i)) {
        if (depth == 1) {
          direct = _Key.direct;
        } else {
          sawNestedKey = true;
        }
      } else if (depth == 1 && c == 'o' && _callbackArg.matchAsPrefix(src, i) != null) {
        hasCallback = true;
      }
    }
    i++;
  }
  return _CallScan(direct ?? (sawNestedKey ? _Key.nested : _Key.missing), hasCallback);
}

List<int> _lineStarts(String s) {
  final starts = <int>[0];
  for (var i = 0; i < s.length; i++) {
    if (s.codeUnitAt(i) == 10) starts.add(i + 1);
  }
  return starts;
}

// ---------------------------------------------------------------------------
// Repo scanning helpers
// ---------------------------------------------------------------------------

/// App-kit widgets that take a tap / change callback, by class name -> file.
Map<String, String> _kitInteractiveWidgets(String repo) {
  final out = <String, String>{};
  for (final dirPath in ['lib/src/core/design/components', 'lib/src/core/widgets']) {
    final dir = Directory('$repo/$dirPath');
    if (!dir.existsSync()) continue;
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || _isGenerated(f.path)) continue;
      final text = f.readAsStringSync();
      if (!RegExp(r'\b(onTap|onPressed|onChanged|onSelected|onSubmitted|onToggle\w*)\b').hasMatch(text)) continue;
      for (final m in RegExp(r'class\s+([A-Z]\w*)\s+extends\s+(StatelessWidget|StatefulWidget|HookWidget|ConsumerWidget)')
          .allMatches(text)) {
        out[m.group(1)!] = _rel(repo, f.path);
      }
    }
  }
  return out;
}

/// Every literal key in lib/, by key -> list of file:line.
Future<Map<String, List<String>>> _allKeyUses(String repo) async {
  final out = <String, List<String>>{};
  final lib = Directory('$repo/lib');
  if (!lib.existsSync()) return out;
  for (final f in lib.listSync(recursive: true).whereType<File>()) {
    if (!f.path.endsWith('.dart') || _isGenerated(f.path)) continue;
    final lines = f.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      if (_isComment(lines[i].trim())) continue;
      for (final m in _keyLiteral.allMatches(lines[i])) {
        out.putIfAbsent(m.group(2)!, () => []).add('${_rel(repo, f.path)}:${i + 1}');
      }
    }
  }
  return out;
}

Future<List<String>> _featuresUsing(String repo, Set<String> classes, String self,
    {required Set<String> exclude}) async {
  final pattern = RegExp(r'\b(' + classes.map(RegExp.escape).join('|') + r')\b');
  final hits = <String, int>{};
  final dir = Directory('$repo/lib/src/features');
  if (!dir.existsSync()) return [];
  for (final f in dir.listSync(recursive: true).whereType<File>()) {
    final rel = _rel(repo, f.path);
    if (!rel.endsWith('.dart') || _isGenerated(rel) || rel == self) continue;
    final folder = RegExp(r'^lib/src/features/([^/]+)/').firstMatch(rel)?.group(1);
    if (folder == null || exclude.contains(folder) || self.startsWith('lib/src/features/$folder/')) continue;
    if (pattern.hasMatch(f.readAsStringSync())) hits[folder] = (hits[folder] ?? 0) + 1;
  }
  final sorted = hits.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return [for (final e in sorted) '${e.key} (${e.value} files)'];
}

// ---------------------------------------------------------------------------
// Diff parsing
// ---------------------------------------------------------------------------

class _Parsed {
  final Map<int, String> added;
  final int removed;
  _Parsed(this.added, this.removed);
}

_Parsed _parseUnifiedDiff(String diff) {
  final added = <int, String>{};
  var removed = 0;
  var newLine = 0;
  final hunk = RegExp(r'^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@');
  for (final line in LineSplitter.split(diff)) {
    final h = hunk.firstMatch(line);
    if (h != null) {
      newLine = int.parse(h.group(1)!);
      continue;
    }
    if (line.startsWith('+++') || line.startsWith('---')) continue;
    if (line.startsWith('+')) {
      added[newLine] = line.substring(1);
      newLine++;
    } else if (line.startsWith('-')) {
      removed++;
    } else if (line.startsWith(' ')) {
      newLine++;
    }
  }
  return _Parsed(added, removed);
}

// ---------------------------------------------------------------------------
// Release risks
// ---------------------------------------------------------------------------

/// Debug / test switches turned on.
final _debugFlagOn = RegExp(
    r'\b([A-Z_]*(DEBUG|TESTING|TEST_MODE|MOCK)[A-Z_]*|\w*(isDebug|debugMode|testMode|isTesting|useMock|mockApi)\w*)\s*=\s*true\b');

/// URLs that point at a non-production backend.
final _nonProdUrl = RegExp(
    r'''https?://(qa|dev[-.]|[^'"\s]*(staging|[.-]qa[.-]|-qa\b|qa-|[.-]dev[.-]|localhost|127\.0\.0\.1|10\.0\.2\.2|ngrok|mock))[^'"\s]*''',
    caseSensitive: false);

/// Lines that are only punctuation once comments are stripped: not worth
/// reporting as "commented out".
final _trivialCode = RegExp(r'^[\s{}()\[\];,]*$');

/// Scans every changed Dart file for things that must not reach master:
/// code commented out on this branch, debug/test flags switched on, and
/// non-production URLs on active (uncommented) lines.
Future<List<Map<String, Object>>> _releaseRisks(String repo, String mergeBase,
    List<String> dartFiles, Set<String> untracked, Map<String, Map<int, String>> added) async {
  final risks = <Map<String, Object>>[];
  for (final path in dartFiles) {
    final adds = added[path];
    if (adds == null || adds.isEmpty) continue;
    final removedCode = <String>{};
    if (!untracked.contains(path)) {
      final diff = await _git(['diff', '-U0', mergeBase, '--', path], repo);
      for (final line in LineSplitter.split(diff)) {
        if (line.startsWith('-') && !line.startsWith('---')) {
          final t = line.substring(1).trim();
          if (!_isComment(t) && !_trivialCode.hasMatch(t)) removedCode.add(_squash(t));
        }
      }
    }
    final lineNos = adds.keys.toList()..sort();
    for (final n in lineNos) {
      final raw = adds[n]!;
      final t = raw.trim();
      final at = '$path:$n';
      if (t.startsWith('//')) {
        final uncommented = t.replaceFirst(RegExp(r'^/{2,}\s*'), '');
        if (!_trivialCode.hasMatch(uncommented) && removedCode.contains(_squash(uncommented))) {
          risks.add({'kind': 'code commented out', 'at': at, 'line': t});
        }
        continue;
      }
      if (_debugFlagOn.hasMatch(t)) {
        risks.add({'kind': 'debug/test flag on', 'at': at, 'line': t});
      } else if (_nonProdUrl.hasMatch(t)) {
        risks.add({'kind': 'non-production URL', 'at': at, 'line': t});
      }
    }
  }
  return risks;
}

String _squash(String s) => s.replaceAll(RegExp(r'\s+'), '');

// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------

bool _isGenerated(String p) {
  final norm = p.replaceAll(r'\', '/');
  return _generated.hasMatch(norm) || _generatedDirs.any(norm.contains);
}

bool _isComment(String trimmed) =>
    trimmed.startsWith('//') || trimmed.startsWith('*') || trimmed.startsWith('/*');

bool _looksLikeCopy(String s, String line) {
  if (s.contains('/') && !s.contains(' ')) return false; // paths, urls
  if (s.startsWith('package:') || s.startsWith('http')) return false;
  if (RegExp(r'^[a-z0-9_]+$').hasMatch(s)) return false; // snake_case ids, event names
  if (RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(s)) return false; // camelCase ids
  if (RegExp(r'Key(<\w+>)?\(\s*$').hasMatch(line.substring(0, line.indexOf(s) < 1 ? 0 : line.indexOf(s) - 1))) {
    return false;
  }
  return s.contains(' ') || RegExp(r'^[A-Z]').hasMatch(s);
}

String _rel(String repo, String path) {
  final r = repo.replaceAll(r'\', '/');
  final p = path.replaceAll(r'\', '/');
  return p.startsWith('$r/') ? p.substring(r.length + 1) : p;
}

Future<String> _defaultBase(String repo) async {
  for (final ref in ['origin/master', 'origin/main', 'master', 'main']) {
    final r = await Process.run('git', ['rev-parse', '--verify', '--quiet', ref], workingDirectory: repo);
    if (r.exitCode == 0) return ref;
  }
  _fail('No base branch found (tried origin/master, origin/main, master, main). Pass --base.');
}

Future<String> _git(List<String> args, String repo) async {
  final r = await Process.run('git', args, workingDirectory: repo, stdoutEncoding: utf8);
  if (r.exitCode != 0) _fail('git ${args.join(' ')} failed: ${r.stderr}');
  return r.stdout as String;
}

Future<String> _gitOut(List<String> args, String dir) async {
  final r = await Process.run('git', args, workingDirectory: dir, stdoutEncoding: utf8);
  if (r.exitCode != 0) throw StateError('${r.stderr}');
  return r.stdout as String;
}

Map<String, String> _parseArgs(List<String> args) {
  final out = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '--base' && i + 1 < args.length) {
      out['base'] = args[++i];
    } else if (a == '--out' && i + 1 < args.length) {
      out['out'] = args[++i];
    } else if (a == '-h' || a == '--help') {
      stdout.writeln('Usage: dart branch_analysis.dart [--base origin/master] [--out <dir>]');
      exit(0);
    } else {
      _fail('Unknown argument: $a');
    }
  }
  return out;
}

Never _fail(String msg) {
  stderr.writeln('branch_analysis: $msg');
  exit(2);
}
