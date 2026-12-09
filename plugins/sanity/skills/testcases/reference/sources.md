# Sources, baselines and precedence

## Production baselines

How each app behaves in production today. The expected result for every
screen a feature touches but does not change.

| Brand | Confluence page | Page id | Repo fallback |
|---|---|---|---|
| iimjobs | [IIMJOBS mobile](https://infoedge.atlassian.net/wiki/spaces/NE/pages/4925685769/IIMJOBS+mobile) | 4925685769 | `docs/product/iimjobs_product_reference.md` |
| hirist | [Hirist Jobseeker App Product Reference](https://infoedge.atlassian.net/wiki/spaces/NE/pages/4925980696/Hirist+Jobseeker+App+Product+Reference) | 4925980696 | `docs/product/hirist_product_reference.md` |

Atlassian site: `infoedge.atlassian.net`. Update this table when a baseline
page moves. Each page states the date it describes ("as of ..."): if a
feature already shipped after that date touches the same screens, say so in
the findings.

## Connectors

| Needed for | Connector |
|---|---|
| Jira story, comments, links; Confluence pages | Atlassian |
| PRDs in Google Docs | Google Drive |
| claude.ai prototypes | Claude artifacts (built in) |
| Figma designs | Figma (optional) |

Missing connector: say which, and mark every source that needed it as unread.

## Source precedence (rule of record)

For **behaviour** (rules, limits, rewards, who sees what), highest first:

1. The newest explicit decision on the story: a dated comment or MOM from
   product (PM, product owner).
2. Acceptance criteria written in the story.
3. The newest PRD.
4. The newest readable prototype's notes and rules.
5. The production baseline, for behaviour the feature does not change.

For **screens and exact copy**:

1. The newest readable prototype or design, unless it contradicts a decision
   above (then the copy is "to confirm").
2. The PRD's content guidelines and quoted copy.
3. The baseline, for screens the feature does not change.

Never: the build, the developer's feature doc, or `docs/missing_tasks`. They
show what was built, not what is correct.

"Newest" goes by the date on the source (comment timestamp, PRD date, version
in the prototype's own heading). A prototype's title and its own heading can
disagree (a "v6 (Copy)" whose page says v7): use the heading, and say so.
