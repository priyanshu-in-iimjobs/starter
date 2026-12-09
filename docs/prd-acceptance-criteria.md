# PRD addendum: acceptance criteria

**For:** product managers and developers writing PRDs in `product/features/<slug>/prd.md`.

The existing PRD template stays as it is. `/sanity:testcases` already reads
its sections:

| PRD section | Used for |
|---|---|
| Slice (what ships) | What must work |
| Key scenarios to design for (ranked) | Main test flows; the rank sets priority |
| Edge cases | Edge and negative tests |
| Fence (what does NOT ship) | Checks that out-of-scope things are not shown |
| Content guidelines | Copy checks |

Test cases are only as precise as these sections. Expected results come
**only** from the PRD and the design spec, never from the code, so anything the
PRD leaves vague becomes "(not specified in PRD)" in the test cases.

## Add one section: Acceptance criteria

Put it at the end of Part A (after "Override"). When it is there, the tool uses
it as is instead of deriving criteria from the other sections.

```markdown
## 15. Acceptance criteria

Brand: Hirist only | iimjobs only | both
Platforms: Android | iOS | both
Entry points: <screen / banner / menu item / deep link value>
Jira: IIMHIRJS-1234

| # | Given | When | Then |
|---|---|---|---|
| AC-01 | a Hirist user following 0 companies | they open Dream Companies | the first-visit layout shows with "0 / 8 selected" |
| AC-02 | a user with 8 companies picked | they tap a 9th company | a toast says "You can add a maximum of 8 companies only" and nothing is added |
| AC-03 | an iimjobs user | they look for the Dream Companies entry point | it is not shown anywhere |
```

## What makes a good criterion

- **Observable:** something a person sees on screen (text, screen, toast, state
  after relaunch). Not "the API is called".
- **One behaviour per row.** "Can follow and unfollow" is two rows.
- **Exact copy** where the wording matters, in quotes.
- **Limits and errors stated:** max counts, empty states, what happens offline.
- **Brand and platform stated** when the feature is not on both.
