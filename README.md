# iimjobs QA tooling

A Claude Code plugin that lets Flutter developers sanity-test their own feature
before raising a PR, and leaves QA a feature history to test from before release
and to build the regression suite from after release.

```
Developer (before PR)            QA (before release)          QA (after release)
/sanity:testcases <JIRA-KEY>  →  manual testing from the  →   regression automation
  story + PRDs + prototypes      extended cases, bugs to      from the sanity cases
  vs production vs branch        Jira                         + Jira history
```

## For developers

- [How to run](docs/how-to-run.md): setup and the one command
- [ValueKey guideline](docs/flutter-key-guideline.md): how to key widgets for automation
- [PRD addendum](docs/prd-acceptance-criteria.md): the acceptance criteria section

## What is in this repo

```
.claude-plugin/marketplace.json        marketplace "iimjobs-qa"
plugins/sanity/
  .claude-plugin/plugin.json
  skills/testcases/
    SKILL.md                           /sanity:testcases
    reference/output-format.md         files and fields it writes
    reference/sources.md               production baselines, connectors, source precedence
    scripts/branch_analysis.dart       branch diff analysis + release risks (read-only)
    scripts/render_testcases.dart      testcases.json -> .md + .csv, with validation
docs/                                  developer handover documents
```

## Status

| Phase | What | State |
|---|---|---|
| 1 | `/sanity:testcases <JIRA-KEY>`: every story source, production baseline, branch diff; test cases, release risks, conflicts, keys, impact | Built (v0.2.0) |
| 2 | Generate Appium tests from `testcases.json`, run on emulator or BrowserStack | Planned |
| 3 | QA: Jira bugs from failed cases, regression suite from feature history | Planned |

## Maintaining

- Check after any change: `claude plugin validate .` and `claude plugin validate ./plugins/sanity`
- When a production reference page moves, update `plugins/sanity/skills/testcases/reference/sources.md`.
- Re-render cases after editing a `testcases.json` by hand:
  `dart plugins/sanity/skills/testcases/scripts/render_testcases.dart <docs/sanity/feature dir>`
- Try the analysis on any branch of the Flutter repo:
  `dart plugins/sanity/skills/testcases/scripts/branch_analysis.dart --base origin/master`
  (run from inside `iimjobs-flutter`)
- Bump `version` in `plugins/sanity/.claude-plugin/plugin.json` before pushing,
  so developers get the update with `claude plugin update sanity@iimjobs-qa`.
