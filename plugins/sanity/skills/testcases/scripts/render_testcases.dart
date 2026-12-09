// Renders testcases.md and testcases.csv from testcases.json.
//
// testcases.json is the source of truth; the Markdown and CSV are always
// generated from it so the three never drift apart.
//
// Usage:
//   dart render_testcases.dart <dir containing testcases.json>
//
// Also checks the JSON: required fields, unique IDs, known enum values, and
// that every acceptance criterion is covered (or marked "extended only").

import 'dart:convert';
import 'dart:io';

const _tiers = {'sanity', 'extended'};
const _priorities = {'P0', 'P1', 'P2'};
const _types = {
  'functional', 'negative', 'edge', 'ui-copy', 'navigation', 'deeplink',
  'gating', 'state', 'impact',
};
const _changeTypes = {'new', 'changed', 'impact', 'brand-gate'};
const _sources = {'prd', 'decision', 'design', 'baseline', 'implementation'};
const _automatable = {'yes', 'needs-keys', 'manual-only'};

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('Usage: dart render_testcases.dart <dir containing testcases.json>');
    exit(2);
  }
  final dir = args.first;
  final file = File('$dir/testcases.json');
  if (!file.existsSync()) _fail('No testcases.json in $dir');
  final Map<String, dynamic> data;
  try {
    data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  } on FormatException catch (e) {
    _fail('testcases.json is not valid JSON: ${e.message}');
  }

  final problems = _validate(data);
  if (problems.isNotEmpty) {
    stderr.writeln('testcases.json has problems:');
    for (final p in problems) {
      stderr.writeln('- $p');
    }
    exit(1);
  }

  final cases = (data['testCases'] as List).cast<Map<String, dynamic>>();
  final acs = (data['acceptanceCriteria'] as List).cast<Map<String, dynamic>>();
  final coverage = _coverage(acs, cases);
  data['coverage'] = coverage;
  // Write the computed coverage back so the JSON stays complete.
  file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));

  File('$dir/testcases.md').writeAsStringSync(_markdown(data, acs, cases, coverage));
  File('$dir/testcases.csv').writeAsStringSync(_csv(cases));

  final sanity = cases.where((c) => c['tier'] == 'sanity').length;
  final covered = coverage.where((c) => (c['sanity'] as List).isNotEmpty || (c['extended'] as List).isNotEmpty).length;
  final confirm = cases.where((c) => c['needsConfirmation'] == true).length;
  stdout.writeln('Rendered testcases.md and testcases.csv: sanity $sanity, '
      'extended ${cases.length - sanity}, ACs covered $covered/${acs.length}, needs confirmation $confirm');
}

// ---------------------------------------------------------------------------
// Validation
// ---------------------------------------------------------------------------

List<String> _validate(Map<String, dynamic> d) {
  final p = <String>[];
  for (final k in ['feature', 'idPrefix', 'branch', 'base', 'brands', 'sources', 'acceptanceCriteria', 'testCases']) {
    if (!d.containsKey(k)) p.add('missing top-level "$k"');
  }
  if (p.isNotEmpty) return p;
  final acIds = <String>{};
  for (final a in (d['acceptanceCriteria'] as List).cast<Map<String, dynamic>>()) {
    final id = a['id'];
    if (id is! String || !acIds.add(id)) p.add('AC id missing or duplicated: $id');
    for (final k in ['text', 'source', 'priority']) {
      if (a[k] == null) p.add('$id: missing "$k"');
    }
  }
  final ids = <String>{};
  for (final c in (d['testCases'] as List).cast<Map<String, dynamic>>()) {
    final id = c['id'];
    if (id is! String || !ids.add(id)) p.add('case id missing or duplicated: $id');
    void oneOf(String k, Set<String> allowed) {
      if (!allowed.contains(c[k])) p.add('$id: "$k" is "${c[k]}", expected one of ${allowed.join(', ')}');
    }
    oneOf('tier', _tiers);
    oneOf('priority', _priorities);
    oneOf('type', _types);
    oneOf('changeType', _changeTypes);
    oneOf('source', _sources);
    oneOf('automatable', _automatable);
    for (final k in ['title', 'preconditions', 'steps', 'expected', 'ac']) {
      if (c[k] == null) p.add('$id: missing "$k"');
    }
    final steps = (c['steps'] as List?) ?? const [];
    final expected = (c['expected'] as List?) ?? const [];
    if (steps.isEmpty) p.add('$id: no steps');
    if (steps.length != expected.length) {
      p.add('$id: ${steps.length} steps but ${expected.length} expected entries (use "" for a step with no check)');
    }
    if (expected.every((e) => (e as String).trim().isEmpty)) p.add('$id: no expected result');
    for (final ac in (c['ac'] as List?) ?? const []) {
      if (!acIds.contains(ac)) p.add('$id: unknown AC "$ac"');
    }
  }
  return p;
}

List<Map<String, Object>> _coverage(List<Map<String, dynamic>> acs, List<Map<String, dynamic>> cases) => [
      for (final a in acs)
        () {
          final s = [for (final c in cases) if (c['tier'] == 'sanity' && (c['ac'] as List).contains(a['id'])) c['id'] as String];
          final e = [for (final c in cases) if (c['tier'] == 'extended' && (c['ac'] as List).contains(a['id'])) c['id'] as String];
          return <String, Object>{
            'ac': a['id'] as String,
            'sanity': s,
            'extended': e,
            'note': s.isEmpty ? (e.isEmpty ? 'NOT COVERED' : 'extended only') : '',
          };
        }(),
    ];

// ---------------------------------------------------------------------------
// Markdown
// ---------------------------------------------------------------------------

String _markdown(Map<String, dynamic> d, List<Map<String, dynamic>> acs, List<Map<String, dynamic>> cases,
    List<Map<String, Object>> coverage) {
  final b = StringBuffer();
  final sanity = cases.where((c) => c['tier'] == 'sanity').toList();
  final extended = cases.where((c) => c['tier'] == 'extended').toList();
  final covered = coverage.where((c) => (c['sanity'] as List).isNotEmpty || (c['extended'] as List).isNotEmpty).length;
  final confirm = cases.where((c) => c['needsConfirmation'] == true).length;
  final head = (d['head'] as String? ?? '');
  final story = d['story'] as String?;

  b.writeln('# ${d['title'] ?? d['feature']}: test cases');
  b.writeln();
  b.writeln([
    if (story != null) 'Story $story',
    'Branch `${d['branch']}`${head.isEmpty ? '' : ' @ `${head.substring(0, head.length < 7 ? head.length : 7)}`'} vs `${d['base']}`',
    'Generated ${(d['generatedAt'] as String? ?? '').split('T').first}',
  ].join(' · '));
  b.writeln();
  b.writeln('Sanity: ${sanity.length} cases · Extended: ${extended.length} cases · '
      'ACs covered: $covered/${acs.length} · Needs confirmation: $confirm cases');
  b.writeln();
  if (d['ruleOfRecord'] != null) {
    b.writeln('> **Rule of record.** ${d['ruleOfRecord']} Cases marked ⚠ depend on a rule the sources disagree on: see `findings.md` section 0.');
    b.writeln();
  }
  final notRead = ((d['sources'] as Map?)?['notRead'] as List?) ?? const [];
  if (notRead.isNotEmpty) {
    b.writeln('> **Not read:** ${notRead.join('; ')}.');
    b.writeln();
  }
  if (d['noPrd'] == true) {
    b.writeln('> No PRD: expected results were taken from the implementation and are not independently verified.');
    b.writeln();
  }

  b.writeln('## Acceptance criteria');
  b.writeln();
  b.writeln('| AC | Criterion | Source | Covered by |');
  b.writeln('|---|---|---|---|');
  for (final a in acs) {
    final cov = coverage.firstWhere((c) => c['ac'] == a['id']);
    final by = [...(cov['sanity'] as List), ...(cov['extended'] as List)].join(', ');
    b.writeln('| ${a['id']}${a['needsConfirmation'] == true ? ' ⚠' : ''} | ${_cell(a['text'])} | ${_cell(a['source'])} | ${by.isEmpty ? '**not covered**' : by} |');
  }
  b.writeln();

  b.writeln('## Sanity (run before raising the PR)');
  b.writeln();
  for (final c in sanity) {
    _case(b, c);
  }
  b.writeln('## Extended (QA, before release)');
  b.writeln();
  const groups = [
    ('Functional, negative and edge', {'functional', 'negative', 'edge', 'deeplink', 'navigation', 'gating'}),
    ('States', {'state'}),
    ('Copy and layout', {'ui-copy'}),
    ('Impact on existing screens', {'impact'}),
  ];
  for (final (name, types) in groups) {
    final sub = extended.where((c) => types.contains(c['type'])).toList();
    if (sub.isEmpty) continue;
    b.writeln('#### $name');
    b.writeln();
    for (final c in sub) {
      _case(b, c);
    }
  }
  return b.toString();
}

void _case(StringBuffer b, Map<String, dynamic> c) {
  b.writeln('### ${c['id']} · ${c['title']} · ${c['priority']}${c['needsConfirmation'] == true ? ' ⚠' : ''}');
  b.writeln('**Preconditions:** ${(c['preconditions'] as List).join('; ')}  ');
  final data = (c['testData'] as List?) ?? const [];
  if (data.isNotEmpty) b.writeln('**Test data:** ${data.join('; ')}  ');
  b.writeln();
  b.writeln('| # | Step | Expected |');
  b.writeln('|---|---|---|');
  final steps = c['steps'] as List;
  final expected = c['expected'] as List;
  for (var i = 0; i < steps.length; i++) {
    b.writeln('| ${i + 1} | ${_cell(steps[i])} | ${_cell(expected[i])} |');
  }
  b.writeln();
  var auto = c['automatable'] as String;
  final keys = (c['missingKeys'] as List?) ?? const [];
  if (auto == 'needs-keys') auto = keys.isEmpty ? 'needs keys' : 'needs keys (${keys.join(', ')})';
  final tail = [
    'Type: ${c['type']}',
    'Change: ${c['changeType']}',
    'Source: ${c['source']}',
    'Automatable: $auto',
    (c['ac'] as List).join(', '),
    if (c['baselineSource'] != null) 'Baseline: ${c['baselineSource']}',
  ].join(' · ');
  b.writeln('$tail  ');
  final notes = (c['notes'] as String?) ?? '';
  if (notes.isNotEmpty) b.writeln('_Note: ${notes}_');
  b.writeln();
}

String _cell(Object? v) => '${v ?? ''}'.replaceAll('|', r'\|').replaceAll('\n', ' ');

// ---------------------------------------------------------------------------
// CSV
// ---------------------------------------------------------------------------

String _csv(List<Map<String, dynamic>> cases) {
  const cols = [
    'ID', 'Tier', 'Priority', 'Type', 'Title', 'Brand', 'Preconditions', 'Test Data', 'Steps',
    'Expected Result', 'AC', 'Automatable', 'Status', 'Jira Bug', 'Tested On', 'Notes',
  ];
  String q(Object? v) => '"${'${v ?? ''}'.replaceAll('"', '""')}"';
  String numbered(List xs) => [for (var i = 0; i < xs.length; i++) '${i + 1}. ${xs[i]}'].join('\n');
  final b = StringBuffer('﻿'); // BOM so Excel reads UTF-8
  b.write('${cols.map(q).join(',')}\r\n');
  for (final c in cases) {
    final expected = c['expected'] as List;
    final exp = [
      for (var i = 0; i < expected.length; i++)
        if ((expected[i] as String).trim().isNotEmpty) '${i + 1}. ${expected[i]}'
    ].join('\n');
    final notes = '${c['needsConfirmation'] == true ? 'NEEDS CONFIRMATION. ' : ''}${c['notes'] ?? ''}'.trim();
    final row = [
      c['id'], c['tier'], c['priority'], c['type'], c['title'], c['brand'],
      numbered(c['preconditions'] as List), numbered((c['testData'] as List?) ?? const []),
      numbered(c['steps'] as List), exp, (c['ac'] as List).join(', '), c['automatable'],
      '', '', '', notes,
    ];
    b.write('${row.map(q).join(',')}\r\n');
  }
  return b.toString();
}

Never _fail(String msg) {
  stderr.writeln('render_testcases: $msg');
  exit(2);
}
