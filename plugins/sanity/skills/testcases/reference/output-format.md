# Output format

All files go in `docs/sanity/<feature>/` in the Flutter repo and are committed
with the feature's PR. They are the feature's history: QA tests from them, and
the automation and regression steps read `testcases.json`.

| File | Written by |
|---|---|
| `testcases.json` | You. The source of truth |
| `testcases.md`, `testcases.csv` | `scripts/render_testcases.dart`, from the JSON. Never edit by hand |
| `findings.md` | You |
| `analysis.json` | `scripts/branch_analysis.dart` |
| `sources/` | Optional: files the person saved because a connector could not read them (Jira attachments) |

## testcases.json

```json
{
  "feature": "refer",
  "title": "Refer a Friend (iimjobs)",
  "idPrefix": "TC_REFER",
  "generatedAt": "2026-12-09T15:00:00+05:30",
  "story": "IIMHIRJS-4305",
  "branch": "feature/refer_iimjobs",
  "head": "706eae533...",
  "base": "origin/master",
  "mergeBase": "baebfc5cb...",
  "brands": ["iimjobs"],
  "sources": {
    "story": "https://infoedge.atlassian.net/browse/IIMHIRJS-4305 (description + 5 comments)",
    "decisions": "Jira comments 23 Nov 2026 (spec) and 25 Nov 2026 (MOM)",
    "prd": "Refer-a-Jobseeker (iimjobs app) PRD, Google Doc <id> (22 Oct 2026)",
    "designSpec": ["claude.ai artifact <slug>: prototype v8 (read in full, 2450 lines)"],
    "baseline": "<Confluence URL> (as of 25 Nov 2026)",
    "featureDoc": "docs/features/refer.md",
    "knownGaps": "docs/missing_tasks/refer.md",
    "notRead": ["Prototype V9 (<slug>): not shared with this account"]
  },
  "ruleOfRecord": "Behaviour: Jira spec comment + MOM. Screens and copy: prototype v8 where it does not contradict the MOM.",
  "noPrd": false,
  "acceptanceCriteria": [
    {
      "id": "AC-18",
      "text": "A slot is used only when a friend's profile becomes complete. A code allows 12 successful referrals.",
      "source": "Jira MOM 25 Nov (PRD says 1 friend; prototypes say many)",
      "priority": "P0",
      "needsConfirmation": true
    }
  ],
  "testCases": [
    {
      "id": "TC_REFER_11",
      "title": "13th friend to complete gets no Pro",
      "tier": "sanity",
      "priority": "P0",
      "type": "edge",
      "ac": ["AC-18"],
      "brand": "iimjobs",
      "changeType": "new",
      "preconditions": ["Referrer A's code has 12 completed referrals"],
      "testData": ["13 new mobile numbers (or backend support to set used slots to 12)"],
      "steps": [
        "Friend N13 signs up with A's code",
        "N13 completes profile and CV while the code is still valid"
      ],
      "expected": [
        "Code is accepted at sign-up",
        "No Pro for N13; no reward for A"
      ],
      "source": "decision",
      "baselineSource": null,
      "automatable": "manual-only",
      "missingKeys": [],
      "needsConfirmation": true,
      "knownGap": false,
      "notes": "Build reads the `used` field from the API but never uses it."
    }
  ]
}
```

`coverage` is computed by the render script and written back; do not write it.

`steps` and `expected` have the same length: `expected[i]` is what to check
after `steps[i]`, or `""` when that step has no check. At least one expected
result per case.

Field values (the render script rejects anything else):
- `tier`: `sanity` | `extended`
- `priority`: `P0` (feature unusable if it fails) | `P1` (important flow) | `P2` (edge, cosmetic)
- `type`: `functional` | `negative` | `edge` | `ui-copy` | `navigation` | `deeplink` | `gating` | `state` | `impact`
- `changeType`: `new` | `changed` | `impact` | `brand-gate`
- `brand`: `hirist` | `iimjobs` | `both`
- `source` (where the expected result comes from): `decision` (story comment/MOM) | `prd` | `design` | `baseline` | `implementation`
- `baselineSource`: the baseline section(s) for `impact` and `changed` cases, e.g. `"baseline 4.31"`; else `null`
- `automatable`: `yes` | `needs-keys` | `manual-only`
- `needsConfirmation`: `true` when the case depends on a rule in the conflict table

## findings.md

```markdown
# Refer a Friend (iimjobs): findings

Story IIMHIRJS-4305 · Branch `feature/refer_iimjobs` @ `706eae5` vs `origin/master` · Generated 2026-12-09

## Sources read
| Source | Read | Notes |
|---|---|---|
| Jira description + 5 comments | All | Spec (23 Nov) and MOM (25 Nov) are the newest decisions |
| Prototype v8 (claude.ai) | All 2,450 lines | Used for screens and copy |
| Prototype V9 (linked from the PRD) | **Not read** | Not shared with this account; ask the PM |

## 0. Before QA starts
### Release risks outside the feature
| # | Where | What | Fix |
### UI that can show a state the server did not grant
| # | Where | What |
### Conflicting rules: confirm with product (N cases marked ⚠)
| Rule | PRD | Prototype vX | Decision (rule of record) | Build |

## 1. Missing keys (blocks automation): N
### <Screen>
| Element | Where | Suggested key |

## 2. Keys to rename: N
| Key | Where | Problem | Suggested |

## 3. PRD vs build
### Possibly not implemented
### Undocumented (confirm with product)
### Contradictions (copy)
| Where | Build | Expected (source) |

## 4. Unverified expectations
## 5. Regression to watch
| Area | Why | Cases |
## 6. Test data needed
## 7. Known gaps
## Removed since last run   (re-runs only)
```

Empty sections say `None.` so a reader knows they were checked.

Suggested keys follow the team's key guideline: camelCase
`<screen><Element><Type>`, letters only, optional `_$index` suffix for list
items (`referCopyCodeButton`, `dreamCompanyTile_$index`).
