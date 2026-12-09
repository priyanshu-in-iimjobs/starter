# ValueKey guideline for automation

**For:** Flutter developers on the iimjobs / Hirist app.
**Why:** the Appium automation finds widgets by `ValueKey`. Without keys, a test
has to find a button by its text or position, and breaks whenever the copy or
layout changes. With keys, the same test keeps working.

`/sanity:testcases` checks every branch against this guideline and lists what
is missing, with file and line.

## The rules

### 1. Every widget a user can act on gets a key

Buttons, text fields, chips, toggles, checkboxes, tabs, list items you can tap,
close/back icons, bottom sheet actions. Also any text a test must read: a
screen title, a counter ("2 / 8 selected"), an empty-state message, an error
message, a toast.

Purely decorative widgets (icons with no tap, images, dividers) don't need one.

### 2. Put the key on the widget itself

All app kit components accept `key` (`AppPrimaryButton`, `AppSecondaryButton`,
`AppDynamicButton`, `AppTextField`, `AppFilterChip`, `AppFilterField`,
`AppSegmentedControl`, `AppListRow`, ...):

```dart
AppPrimaryButton(
  key: const ValueKey('dreamCompaniesAddButton'),
  label: 'Add 2 companies',
  onTap: _save,
)

AppTextField(
  key: const ValueKey('addDreamCompanyNameField'),
  hint: 'E.g. Google',
  ...
)
```

For a raw `InkWell` / `GestureDetector`, key the `InkWell` itself, not a
`Container` around it.

### 3. Naming: `<screen><Element><Type>` in camelCase

| Part | Example |
|---|---|
| screen | `dreamCompanies`, `addDreamCompany`, `dreamJobs` |
| element | `Add`, `Name`, `Location`, `Following` |
| type | `Button`, `Field`, `Chip`, `Tile`, `Tab`, `Toggle`, `Text`, `Sheet` |

Good: `dreamCompaniesAddButton`, `addDreamCompanyNameField`, `dreamJobsLocationChip`,
`dreamCompaniesCounterText`.

Not allowed:

| Key | Problem |
|---|---|
| `'loading'`, `'error'`, `'list'` | Generic: used on several screens, so a test can't tell them apart |
| `'dream-companies-feed-banner'` | Hyphens: use camelCase |
| `'Save'`, `'Course Type'` | Capital first letter, spaces |
| `'top10Jobs'` | **Digits.** The automation builds list keys by replacing `0` with the index, so any other digit in a key breaks it |

### 4. List items: add `_$index`

```dart
itemBuilder: (context, index) => DreamCompanyTile(
  key: ValueKey('dreamCompanyTile_$index'),
  ...
)
```

The index is the only place a number is allowed. If an item contains its own
buttons, key those too: `dreamCompanyTileRemoveButton_$index`.

### 5. Keys must be unique on screen, and stable

- Two widgets on the same screen never share a key.
- Don't rename a key once it ships: tests depend on it. If you must, mention it
  in the PR so the automation can be updated.

### 6. State keys for `AnimatedSwitcher` can double as test keys

Keys like `ValueKey('loading')` used only so `AnimatedSwitcher` animates are
fine for Flutter, but tests can't use them. Give them descriptive names and they
serve both purposes:

```dart
AnimatedSwitcher(
  child: switch (state) {
    Loading() => const _Skeleton(key: ValueKey('dreamCompaniesLoadingState')),
    Error()   => _ErrorView(key: const ValueKey('dreamCompaniesErrorState')),
    Loaded()  => _Content(key: const ValueKey('dreamCompaniesContent')),
  },
)
```

### 7. Components with items inside (tabs, segmented controls)

A key on `AppSegmentedControl` identifies the control, not its "Jobs" /
"Companies" segments. Tests can tap a segment by its visible text. If the text
is not unique on the screen, ask for the component to accept per-segment keys
rather than working around it.

## Building the APK for automation

Keys are only reachable when the Flutter driver extension is on, which needs
a debug build with the automation flag:

```
flutter build apk --debug --dart-define=AUTOMATION_DEBUG=true --flavor hirist -t lib/main_hirist.dart
```

Use `--flavor iimjobs -t lib/main_iimjobs.dart` for iimjobs. Never ship a build
with `AUTOMATION_DEBUG=true`.

## Check your branch

From the Flutter repo, on your feature branch, run in Claude Code:

```
/sanity:testcases
```

Section 1 of `docs/sanity/<feature>/findings.md` lists every missing key, with
file:line and a suggested name.
