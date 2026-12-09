# Testing your feature from its Jira story: how to run

**For:** Flutter developers, and QA. About 15 minutes the first time, then one command per story.

## What you get

Give it the Jira story. It reads everything linked in the story (PRDs, prototypes,
comments and decisions), compares it with how the app works in production today
and with your branch, and writes to `docs/sanity/<feature>/`:

| File | What it is |
|---|---|
| `testcases.md` | **Sanity** cases you run before the PR, then **extended** cases QA runs before release |
| `testcases.csv` | The same, for Excel or Google Sheets, with Status, Jira Bug and Tested On columns |
| `findings.md` | Your to-do list: release risks, rules product must confirm, PRD vs build gaps, missing keys |
| `testcases.json`, `analysis.json` | Machine-readable, for automation and regression later |

## One-time setup

1. **Claude Code** installed and signed in.
2. **The plugin.** Open `iimjobs-flutter` in Claude Code and accept the prompt to
   install `sanity`. If there is no prompt, run:
   ```
   claude plugin marketplace add <git URL of the QA tooling repo>
   claude plugin install sanity@iimjobs-qa
   ```
   then `/reload-plugins` in an open session.
3. **Connectors** in your Claude settings (Settings > Connectors):
   - **Atlassian**, for Jira and Confluence
   - **Google Drive**, because many PRDs are Google Docs
4. **Dart on your PATH** (it comes with Flutter): `dart --version` should work.

## Each story

1. Build the feature and add `ValueKey`s as you go ([key guideline](flutter-key-guideline.md)).
2. In `iimjobs-flutter`, on your feature branch, open Claude Code and run:
   ```
   /sanity:testcases IIMHIRJS-4305
   ```
3. Open `findings.md`:
   - **Section 0** first: anything that must not merge (staging URLs, debug flags,
     commented-out code) and UI that could tell users something the server did not
     grant. Fix these.
   - Send the **conflicting rules** table to your PM. Cases marked ⚠ depend on it.
   - Add the **missing keys**.
   Run the command again until section 0 and the keys are clean.
4. Run the **Sanity** cases at the top of `testcases.md` on an emulator or
   BrowserStack. Fix what fails.
5. Commit `docs/sanity/<feature>/` with your PR. QA tests from it before release.

## Options

| Option | Use it when |
|---|---|
| `--branch origin/feature/x` | You (or QA) want to test a branch without checking it out. Your working copy is not touched |
| `--base origin/<branch>` | Your branch does not come from `master` |
| `--brand iimjobs` or `hirist` | The story does not make the brand clear |
| `--feature <name>` | You want a different output folder name than the branch gives |
| `--prd <path or URL>` | A PRD is not linked from the story |

## Good to know

- It reads **every** link in the story and its comments, plus links inside the PRDs.
  `findings.md` starts with what it read and what it could not. If something could
  not be read (a prototype not shared with you, a Jira attachment), ask its owner to
  share it, or save the file in `docs/sanity/<feature>/sources/` and run again.
- When sources disagree, the newest product decision (a dated comment or MOM on the
  story) decides behaviour, and the newest prototype decides screens and copy. Your
  code never decides what is correct.
- Without `--branch`, it compares your branch, **including uncommitted changes**, with
  `origin/master`.
- It never changes your code. It only writes `docs/sanity/<feature>/`.
- Running it again keeps test case IDs stable and lists what changed.

## Coming next

- **Automated run:** Appium tests generated from `testcases.json`, run on a local
  emulator or BrowserStack.
- **For QA:** Jira bugs from failed cases, and the regression suite after release.
