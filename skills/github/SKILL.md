---
name: github
description: Generate a Spotify-Wrapped-style dashboard (randomly themed as a Hackers 1995 terminal, a neon arcade cabinet, a New Year's Eve celebration, a garish 90s Geocities homepage, GitHub's own native dark-mode UI, a mid-2000s social profile, a plain classified-ads listing, an old link-aggregator front page, a 1997 starfield homepage, or a neon light-grid) of the logged-in GitHub user's own yearly activity — commits, lines added/removed, PRs, reviews, issues, top languages, top repos, streaks, and other highlights — saved as a local HTML file and published to wr4pped.dev as a shareable link. Use when the user asks for a "GitHub wrapped", a yearly GitHub recap/stats dashboard, "my GitHub year in review", or runs /wr4pped:github [year].
user-invocable: true
argument-hint: "[year]"
---

Generate a "GitHub Wrapped" dashboard: a Spotify-Wrapped-style recap of the currently-authenticated GitHub user's activity for one year, in a theme **randomly picked by the skill** (Step 5a, not chosen by the user) from eleven options — the hacking-terminal look of *Hackers* (1995), a neon pixel-art arcade cabinet, a gold-and-champagne New Year's Eve celebration with confetti, an intentionally-garish 90s Geocities homepage pastiche, GitHub's own real dark-mode UI, a mid-2000s social-network profile with a Top 8, a bare-bones classified-ads listing, an old link-aggregator front page with vote arrows, a quiet 1997 starfield homepage, a 2010-style neon light-grid, or a mid-90s online pizza-ordering page — saved as a local HTML file (Step 8), then published to `wr4pped.dev` as a shareable link (Step 10).

This skill is **self-only by design**: it always reports on the `gh`-authenticated account, never an arbitrary username. That's what makes it possible to get real private-repo numbers instead of GitHub's public-profile-safe (and heavily masked) contribution stats — see Step 3.

**When accuracy and speed conflict, accuracy wins.** This dashboard gets shared around — the whole point is that it's complete and correct. Use the batching and efficiency tricks below (GraphQL aliases, totals instead of itemized pages, etc.) because they're genuinely the more efficient path, not as an excuse to settle for less data — but if a choice ever comes down to "faster but partial" vs. "slower but complete," take complete. Never stop early, sample, or extrapolate from partial results to save time. The only acceptable approximations are the ones called out explicitly below as structural API limitations (not laziness), and those get flagged to the user in the dashboard itself rather than silently passed off as exact.

## Step 1: Parse the invocation

Extract optional `[year]` from the arguments. Also note whether the user asked to keep this run local ("don't publish", "local only"); Step 10 uses it.

If omitted, default to the **most recently completed calendar year** (i.e. last year, not the current in-progress year) — a "wrapped" looks back at a finished year. Compute this from today's date; don't guess.

## Step 2: Verify `gh` and resolve the user

```
gh auth status
```

If this fails, tell the user to run `gh auth login` and stop.

```
gh api graphql -f query='query { viewer { login id } }'
```

Record `login` and `id` (the GraphQL node ID) — both are needed in Step 3.

### 2a. Check for cached data before doing anything expensive

Before asking the work-profile question or fetching anything, check whether `<this skill's base directory>/output/<login>-<year>.json` already exists (this is the same file Step 5 writes). This check is nearly free (one local file read) and can save every call in Step 3.

- **If a cached file exists but its `generatedAt` isn't a number** (a file from before the current format, with dates and labels as strings): treat it as if no cache existed and go on to Step 2b. Don't offer to reuse it: those files carry co-author names and emails and free-text notes that the dashboard no longer publishes, and Step 5 will overwrite it.
- **If a cached file in the current format exists**: read it and tell the user cached data for `<login>-<year>` was found, including when it was generated so they know how stale it is (`generatedAt` is Unix seconds; show it as a date). Then ask (via `AskUserQuestion`) whether to **reuse it** (skip straight to Step 5a using this file — no GitHub API calls at all) or **refresh it** (proceed with Step 2b and Steps 3-5 as normal, overwriting the cache per Step 5).
  - If the user chooses **reuse**: check whether the cached file already has an `isWorkProfile` field.
    - If present, skip Step 2b entirely (reuse the stored value) and jump straight to Step 5a.
    - If missing (an older file from before this field existed), ask Step 2b's question once, write the answer into the existing cached file (patch just that one field, no full refresh), then jump to Step 5a.
  - If the user chooses **refresh**: proceed to Step 2b, then Step 3, as if no cache existed. Step 5 will overwrite the cache with the freshly-pulled data.
- **If no cached file exists**: proceed to Step 2b, then Step 3, as normal.

### 2b. Ask whether this is a work profile

Streak-based stats (longest streak, longest gap, streak-at-year-end) implicitly assume contributions can land on any day. For an account used mainly for a **M–F day job**, that assumption breaks: a streak structurally caps out around 5 days no matter how dedicated someone is, and "longest gap" just measures the same ~2-day weekend over and over — these aren't behavior, they're the shape of a calendar. Showing them anyway produces a dashboard that looks insightful but just says "you work Monday through Friday," which isn't a stat worth a tile. (The weekend-ratio/work-life-balance badge is *not* in this bucket — see Step 7's badge-row guidance for why it stays ungated.)

Before fetching any data, ask the user (via `AskUserQuestion`) whether this GitHub account is primarily a **work profile** (used mostly for a day job with a regular M–F cadence) or a **personal/open-source profile** (side projects, OSS, weekends, no fixed schedule). Record the answer as `isWorkProfile` (boolean) — it's needed before Step 6 decides what to render, and asking now (before the expensive fetch in Step 3) means a quick answer doesn't get delayed behind data-gathering.

This step is reached only when Step 2a found no reusable cache (no cached file, or the user chose to refresh). This only changes *presentation*, never data collection: Step 3/4 still compute every stat (streaks, gap, weekend ratio, WLB badge) regardless of the answer — cutting them from collection would make the blob schema conditional, which breaks the "stable fields for future themes" goal from Step 5. The gating happens only in Step 6/7, where `isWorkProfile` is written into the data blob and the renderer uses it to decide what to show.

## Step 3: Fetch activity — why not just one GraphQL call

Only reached if Step 2a found no cache to reuse (no cached file, or the user chose to refresh).

GitHub's `contributionsCollection.*ContributionsByRepository` fields (what a naive first pass would reach for) **exclude private repos from any per-repo breakdown**, even when the viewer *is* the authenticated user with full read access — it's the same privacy boundary that turns private squares gray-and-anonymous on a public profile page. The aggregate `contributionCalendar.totalContributions` number is accurate (it counts private activity), but anything broken out by repo, language, or exact commit/PR/issue count is silently short-counted. Confirmed behavior, not a token/scope bug — don't try to "fix" it by requesting more scopes.

So this skill uses **three data sources for three different jobs**, and never relies on the by-repository breakdown fields at all:

### 3a. Contribution calendar (for the heatmap + streaks) — 1 GraphQL call

```
gh api graphql -f query='
query($login: String!, $from: DateTime!, $to: DateTime!) {
  user(login: $login) {
    followers { totalCount }
    contributionsCollection(from: $from, to: $to) {
      contributionCalendar {
        totalContributions
        weeks { contributionDays { date contributionCount weekday } }
      }
    }
  }
}' -F login="<login>" -F from="<YEAR>-01-01T00:00:00Z" -F to="<YEAR>-12-31T23:59:59Z"
```

This field is fine to use as-is — the calendar's day-by-day *counts* aren't masked, only the per-repo attribution is. Use it only for the heatmap grid and the streak/busiest-day/weekday-distribution/most-active-month derived stats in Step 4. Costs 1 point against the **core** rate limit (5000/hr).

### 3b. Real commit/PR/issue/review counts and repo discovery — Search API

Use `gh api search/commits` and `gh api search/issues` (never the contribution-breakdown fields) for real, unmasked numbers:

```
gh api -X GET search/commits -f q="author:<login> author-date:<YEAR>-01-01..<YEAR>-12-31" -f per_page=100
gh api -X GET search/issues  -f q="author:<login> type:pr created:<YEAR>-01-01..<YEAR>-12-31"
gh api -X GET search/issues  -f q="author:<login> type:issue created:<YEAR>-01-01..<YEAR>-12-31"
gh api -X GET search/issues  -f q="author:<login> type:pr is:merged merged:<YEAR>-01-01..<YEAR>-12-31"
gh api -X GET search/issues  -f q="author:<login> type:issue is:closed closed:<YEAR>-01-01..<YEAR>-12-31"
gh api -X GET search/issues  -f q="reviewed-by:<login> type:pr updated:<YEAR>-01-01..<YEAR>-12-31"
```

- The commit search is for finding repos, not for the commit count (Step 4 sums 3c instead). Paginate its `items` (100/page) through **every page available** to collect the **full distinct set of `repository.full_name` values** touched this year — that repo list feeds Step 3c, and an incomplete repo list means an incomplete dashboard. Don't stop early to save requests.
- While you're already paginating those `items`, harvest `commit.author.date` from every item at no extra request cost — each one carries the commit's original local UTC offset (e.g. `"2026-09-04T15:51:51.000-06:00"`), not normalized to UTC. Keep every `(date-with-offset, repository.full_name)` pair; Step 4 derives the night-owl/early-bird badge and the first/last commit of the year from this list. Don't discard it after counting repos — it costs nothing to keep and re-fetching it later would cost a full re-scan.
- The five issue-search calls only need `.total_count` from a single page each — no pagination needed there since the total itself is all that's wanted.
- The reviewed-by query is an approximation for "reviews given" (it counts PRs reviewed, not individual review submissions) — this one's a genuine API-shape limitation, not a shortcut, since the search API has no direct review-event count. Note it to the user as a known approximation; don't try to work around it with extra calls.
- **The Search API's 1000-result cap**: a single search query can only return 1000 results total, no matter how many pages you request. If `author-date:<YEAR>-01-01..<YEAR>-12-31` alone would exceed that (i.e. `.total_count` for the full year is at or near 1000), **split the query into sub-ranges** (e.g. by month or quarter) and run several capped-under-1000 searches instead of one that truncates — this is exactly the kind of extra work that's worth doing for completeness. Merge the repo sets found across sub-range queries.
- **Rate limiting**: the Search API is capped at **30 requests/minute** (vs. 5000/hour for core). This limits your *pace*, not your *scope* — if a thorough scan needs more than 30 requests, pause and let the limit reset (`gh api rate_limit --jq .resources.search` to check remaining/reset time) rather than cutting the scan short. A 429 or rate-limit error means "wait and retry," never "give up and approximate."

### 3c. Lines added/removed per repo — batched GraphQL (not insane, just needs batching)

Aggregating total lines added/removed is doable and worth doing, but only if done as **batched, author-filtered commit history**, not one REST call per commit (`repos/{owner}/{repo}/commits/{sha}` for ~1000+ commits would blow through the core rate limit for no good reason and is far slower).

For each repo discovered in 3b, pull the default branch's commit history filtered to this user's author ID and the year's date range, using GraphQL **aliases to batch several repos into one request**:

```
gh api graphql -f query='
query($id: ID!) {
  repo0: repository(owner: "<owner0>", name: "<name0>") {
    defaultBranchRef { target { ... on Commit {
      history(first: 100, since: "<YEAR>-01-01T00:00:00Z", until: "<YEAR>-12-31T23:59:59Z", author: {id: $id}) {
        totalCount
        nodes { additions deletions parents { totalCount } committedDate }
        pageInfo { hasNextPage endCursor }
      }
    } } }
  }
  repo1: repository(owner: "<owner1>", name: "<name1>") { ... same shape ... }
}' -f id="<id>"
```

- **Batch size**: group ~5-10 repos per call (aliased), not all of them at once — large alias batches risk hitting GraphQL's query-cost/node limits and make a single failure harder to isolate, which actually costs more time overall (failed calls need re-work). For every repo found in 3b (including sub-range queries), run through all the batches needed — covering every touched repo is the point, however many batches that takes.
- **Pagination**: `first: 100` covers the common case, but when `pageInfo.hasNextPage` is true for a repo (i.e. this user made >100 commits to it this year), **keep paginating that repo** with `after: "<endCursor>"` until `hasNextPage` is false. Don't settle for the first 100 commits of a repo and call it close enough — every page matters for an accurate lines-added/removed total.
- Sum `additions`/`deletions` across **all** pages/repos for the total lines-added/removed stat; `totalCount` per repo doubles as a trustworthy per-repo commit count (more reliable than the search API's raw item count, which can include commits later rewritten or on non-default branches).
- **Caveat to carry into the dashboard**: this only sees commits that landed on each repo's *default branch*, and additions/deletions on merge commits are often reported as 0 by Git itself — this is a structural property of what Git/GitHub report, not something more calls can fix. Flag it in the dashboard as a methodology note (e.g. "default-branch commits only") rather than presenting the number with false precision.

### 3d. Comments, organizations, and new repos created — cheap extras from data already in hand or one more paginated GraphQL field

- **Total comments**: GitHub's search API has no "comment count" query, so use `user.issueComments` via GraphQL instead, paginated fully (100/page via `first`/`after`):
  ```
  gh api graphql -f query='
  query($login: String!, $cursor: String) {
    user(login: $login) {
      issueComments(first: 100, after: $cursor) {
        pageInfo { hasNextPage endCursor }
        nodes { createdAt }
      }
    }
  }' -F login="<login>" -f cursor="<cursor-or-omit-on-first-call>"
  ```
  Paginate through **every page** (this connection has no server-side date filter, so there's no way to stop early without risking an undercount) and count how many `createdAt` values fall within the target year. This is a `core`-rate-limit call (cheap, 5000/hr), not `search` — one call per 100 comments, not per request-minute-limited search call. For a very prolific commenter this can be dozens of pages; that's fine, keep paginating per the accuracy-over-speed principle. (`user.commitComments` exists too but is typically near-zero for most workflows — check it once; if it's consistently 0 for this user, skip paginating it in future runs for this same login, but always check at least once per run.)
- **Distinct organizations**: free — derive from the repo list already collected in 3b. Take the owner segment (the part before `/`) of each `repository.full_name`, dedupe, count. No new API calls.
- **New repos created this year**, and **repos forked this year**: one `gh api graphql` query on `user.repositories` with `ownerAffiliations: OWNER`, filtered client-side to `createdAt` starting with the target year, covers both:
  ```
  gh api graphql -f query='
  query($login: String!) {
    user(login: $login) {
      createdAt
      repositories(first: 100, ownerAffiliations: OWNER, orderBy: {field: CREATED_AT, direction: DESC}) {
        totalCount
        totalDiskUsage
        nodes { nameWithOwner createdAt isPrivate isFork }
      }
    }
  }' -F login="<login>"
  ```
  This one field (unlike `contributionsCollection`'s breakdowns) is **not** subject to the private-repo masking from Step 3's opening explanation — `isPrivate` just tells you which repos are private, it doesn't exclude them from the list. If `totalCount` exceeds 100, paginate the same way as everywhere else in this skill (full coverage, no early stopping) — most individual accounts won't hit this, but don't assume.
  - **New repos created**: count of `nodes` where `createdAt` falls in the target year.
  - **Repos forked this year**: count of `nodes` where `createdAt` falls in the target year **and** `isFork` is `true` — this is "repos you forked from others," not forks *of* your own repos (GitHub's `forkCount` field on a repo counts the latter; that's a different stat and isn't what's wired up here).

- **Gists created this year** (public and secret): one paginated `viewer` query, newest first, so it can stop at the first gist created before the target year:
  ```
  gh api graphql -f query='
  query($cursor: String) {
    viewer {
      gists(first: 100, after: $cursor, privacy: ALL, orderBy: {field: CREATED_AT, direction: DESC}) {
        pageInfo { hasNextPage endCursor }
        nodes { createdAt isPublic }
      }
    }
  }' -f cursor="<cursor-or-omit-on-first-call>"
  ```
  Count the nodes whose `createdAt` falls in the target year, split by `isPublic`. Secret gists only come back for the authenticated user's own account (and need the `gist` scope that `gh auth login` grants by default), so this skill always queries `viewer`, never `user(login:)`. Only `createdAt` and `isPublic` are read: no gist names, descriptions or files.

**General rate-limit discipline for this skill**: prefer the efficient path by default — batch calls where batching is free (GraphQL aliases, totals instead of itemized pages), and use the fewest requests that still get complete, accurate data. That efficiency is usually enough to keep this quick. But if the two ever trade off against each other, don't cut scope to save time: check `gh api rate_limit --jq '.resources.core, .resources.search'` proactively before a large batch of calls, and if a limit is close to exhausted, pause until it resets (the same call reports the reset timestamp) rather than stopping short. The one thing to never do is retry a failed call in a tight loop with no backoff; wait for the specific condition (rate-limit reset, transient network error) to clear, then retry.

**Error handling:**
- `gh api graphql -f query='query { viewer { login } }'` failing → auth problem, handled in Step 2.
- Zero `totalContributions` (after Step 4 drops neighbouring-year days) and zero `total_count` across all 3b searches → don't error. Proceed to Step 4/5 and render a themed empty state (see Step 6).

## Step 4: Compute derived stats

From 3a's `contributionCalendar.weeks[].contributionDays[]` array (flatten to one ordered list of `{date, contributionCount, weekday}`, then drop every entry whose `date` falls outside `<YEAR>-01-01`..`<YEAR>-12-31`: 3a's UTC `from`/`to` can pull in a day from the neighbouring year, and every stat below covers the target year only, so a streak can't start before January 1 and a neighbouring day can't count toward weekdays, months or the weekend ratio). Then recompute `totalContributions` as the sum of `contributionCount` over this filtered list, and use that sum (not 3a's `contributionCalendar.totalContributions`, which can include the dropped day) everywhere below and as `totals.contributions` in Step 5, so the hero total, weekend ratio and weekly averages match the heatmap:

- **Longest streak** and **current streak** (as of the last day in range): longest/most-recent run of consecutive days with `contributionCount > 0`.
- **Longest gap**: longest run of *consecutive zero-contribution days* — the inverse of longest streak, with its start/end date.
- **Busiest single day**: max `contributionCount`, with its date.
- **Busiest single week**: max 7-day rolling sum of `contributionCount` over the flattened list, with its start date.
- **Weekday distribution**: sum `contributionCount` grouped by `weekday` (0=Sunday..6=Saturday) for all 7 days, not just the max — this feeds a split-bar visualization (see Step 7), so keep every day's total and its share of the week's grand total. The busiest weekday is just whichever day in this list has the highest share; no separate "busiest weekday" stat is needed once this list exists.
- **Most active month**: sum by month parsed from `date`.
- **Active days**: count of days with `contributionCount > 0`.
- **Active weeks**: count of the 52 calendar weeks with at least one day where `contributionCount > 0`.
- **Weekly averages**: `totalContributions / 52` (all-weeks average) and `totalContributions / activeWeeks` (active-weeks average) — present both; the active-weeks figure is the more honest "real pace" number since it doesn't get diluted by vacations/quiet stretches.
- **Weekend ratio**: (sum of `contributionCount` where `weekday` is 0 or 6) ÷ `totalContributions`, as a percentage.
  - **Work-life-balance badge**, derived from that ratio — four tiers, every ratio lands in exactly one, no `null` case:
    - `0–5%` → `"WLB WARRIOR"`
    - `5–10%` → `"WEEKEND OPSEC"`
    - `10–20%` → `"SIDE QUEST GRINDER"`
    - `20%+` → `"GLUTTON FOR PUNISHMENT"`
  - The blob stores the badge as an ID, not its label: `wlb-warrior`, `weekend-opsec`, `side-quest-grinder`, `glutton-for-punishment` (see Step 5).

From 3b's harvested `(date-with-offset, repository.full_name)` commit list (see 3b):

- **First commit of the year** and **last commit of the year**: min/max by date — just the date, no repo name (see Step 5's "no repo/org names" note).
- **Schedule badge**: bucket every commit by **local hour** (parse the hour from each commit's own UTC-offset timestamp — don't convert to UTC or to the runner's local time first, or the badge reflects the wrong clock). Buckets: `NIGHT` = hour in [22:00, 04:00), `MORNING` = hour in [05:00, 09:00), `DAY` = everything else. Find the plurality bucket — every commit history lands in exactly one, no `null` case:
  - `NIGHT` → badge `"NIGHT OWL"`
  - `MORNING` → badge `"EARLY BIRD"`
  - `DAY` → badge `"DAY BEE"`

  The blob stores the badge as an ID: `night-owl`, `early-bird` or `day-bee` (see Step 5).

  Keep the winning bucket's share (%) alongside the badge for context.

From 3b + 3c:

- **Real commit count**: sum of per-repo `totalCount` from 3c, always. Don't fall back to the commit search's `.total_count`, even when some 3b repos return nothing in 3c (deleted, no longer accessible, or commits only on other branches): the dashboard has no way to mark a count as an estimate, and the commit total must cover the same commits as the line counts and averages built from 3c.
- **Lines added / removed**: sums from 3c.
- **Net lines**: `linesAdded - linesRemoved`.
- **Deletion ratio**: `linesRemoved / (linesAdded + linesRemoved)`, as a percentage — how much of the user's changed code was cleanup/removal rather than addition.
- **Average commit size**: `(linesAdded + linesRemoved) / commits`.
- **Divide-by-zero guard for every ratio in this step**: when a denominator is 0 (no 3c commits, no changed lines, no active days, no PRs), write `0` for that ratio. The commit count comes only from 3c, so it can be 0 even when 3b's search found commits (every 3b repo deleted, inaccessible, or with commits only off the default branch). Never write `NaN`, `Infinity` or `null`: Python's `json.dumps` writes `NaN`, which isn't valid JSON, and wr4pped.dev rejects a blob whose averages aren't numbers.
- **Biggest single commit**: the one commit (across all of 3c's `nodes`) with the highest `additions + deletions`; keep just the two numbers — no repo name (see Step 5's "no repo/org names" note).
- **PRs opened**, **issues opened**, **reviews given (approx.)**, **PRs merged**, **issues closed**: `.total_count` from the five issue-search queries in 3b. PRs merged counts the user's own PRs merged during the year (whenever they were opened); issues closed counts issues the user opened that were closed during the year, by anyone (the search API can't tell who closed them). Write them as `totals.pullRequestsMerged` and `totals.issuesClosed`.
- **Review-to-PR ratio**: `reviewsGiven / pullRequestsOpened` (guard against divide-by-zero if no PRs were opened) — a ratio notably above 1 is worth calling out as "gives more than they ask for."
- **Languages**: per repo touched (from 3b's repo list), fetch `primaryLanguage.name` (one cheap field, can be folded into the 3c GraphQL batch per repo) and weight by that repo's commit `totalCount` from 3c; sum per language. Skip any repo whose `primaryLanguage` is `null` (GitHub detected no language, or 3c returned nothing for the repo because it was deleted or can't be reached): wr4pped.dev rejects a language entry without a name. Skipped repos still count toward the commit and line totals; they're just left out of `languages`, so the percentages cover the commits that have a language. Keep **every** distinct language, not just a top few — each one's `weight / totalWeight` is a real percentage of the whole, and trimming the list would make those percentages not add up to 100%. Sort descending by weight. This `weight` (commit-count-based) is what drives the Code tab's language bar — keep it as-is for that purpose. The full list is still written even though the bar shows only the top five: the percentages and the "out of X total" count come from it.
- **Distinct language count**: `length` of the commit-weighted `languages` list (`totals.distinctLanguages`).
- **Merge vs. direct commits**: from 3c's `parents.totalCount` on every commit node (already fetched once `parents { totalCount }` is added to the 3c query) — a commit with `parents.totalCount > 1` is a merge commit, everything else (0 parents for an initial commit, or 1 for a normal commit) counts as direct. Sum both counts across every repo/page. Gives a `mergeCommits` / `directCommits` split and a merge ratio (`mergeCommits / commits`).
- **Cleanup commits** (`totals.cleanupCommits`): count of 3c commit nodes whose `deletions > additions`, across every repo/page — commits that left the codebase smaller than they found it. Merge commits usually report 0/0 and so never count.
- **Repos per active week** (`averages.reposPerActiveWeek`) and **most repos in one week** (`totals.peakWeekRepos`): bucket every 3c commit node by week using its `committedDate`, converted to the user's `timeZone` (Step 5) and keyed by the Sunday that starts its week (the same Sunday-start weeks as 3a's calendar). For each week, count the distinct repos with at least one commit. `reposPerActiveWeek` is the mean of those counts over weeks with at least one commit, rounded to one decimal; `peakWeekRepos` is the largest count. Both are 0 when there are no 3c commits. Repo names are only used for the count and never written.
- **Drive-by repos** (`totals.driveByRepos`): count of repos whose 3c `totalCount` is exactly 1 — repos that got a single commit from the user this year. Write 0 when there are none; the dashboard hides the tile at 0.
- **Code velocity**: `(linesAdded + linesRemoved) / activeDays` (from `totals.activeDays`, computed in the calendar section above) — lines of code changed per day actually worked, a more code-shaped pace metric than a repo/account count.

From 3d:

- **Total comments**: count of `issueComments` nodes whose `createdAt` falls in the target year.
- **Distinct organizations**: count of distinct owner segments across the 3b repo list.
- **New repos created**: count of `repositories.nodes` whose `createdAt` falls in the target year.
- **Repos forked this year**: count of `repositories.nodes` whose `createdAt` falls in the target year and `isFork` is `true`.
- **Gists created** (`totals.gistsPublic`, `totals.gistsSecret`): the public and secret counts from 3d's gist query.
- **Repo storage** (`totals.repoStorageKb`): `repositories.totalDiskUsage` from 3d's repo query, in kilobytes, as GitHub reports it (read it from the first page; it covers every owned repo, not just that page). A current snapshot, not a this-year figure. Always written; the dashboard hides it on work profiles, where most code lives in an employer's org rather than the user's own repos.
- **Account-age badge** (`badges.accountAge`): the account's age as of the wrapped year, not as of today, so a 2023 dashboard shows how old the account was in 2023. Count whole years from the user's `createdAt` (3d's repo query) to the end of the target year (December 31, 23:59:59 in the blob's `timeZone`), or to `generatedAt` if that comes first (a year still in progress). If `createdAt` falls after that cutoff (wrapping a year before the account existed), use 0. Write it as a tier ID, never the date itself: `newborn` (0–1), `toddler` (2–5), `preteen` (6–9), `adolescent` (10–13), `teenager` (14–17) or `adult` (18+).

`followers.totalCount` (from 3a's query) is a current snapshot, not year-specific — label it that way in the dashboard.

## Step 5: Write the data blob

Write every computed stat to a single JSON file **before** touching any HTML. Store it in an `output/` subdirectory next to this `SKILL.md` (i.e. `<this skill's base directory>/output/<login>-<year>.json` — create the `output/` directory if it doesn't exist yet). That keeps each year's pulled data on disk next to the skill that produced it, rather than in a temp directory that gets wiped, so it's there to re-render against (new theme, tweaked copy) without re-hitting the GitHub API. The HTML is always generated *from* this file, never assembled directly from API responses — that's what lets a future theme swap (or a different visual take on the same year) reuse this step's output untouched. `output/` is gitignored (see `output/README.md`) — these are per-user generated files, not skill source, and never get committed.

This step is only reached via the refresh path (Step 2a found no cache, or the user explicitly chose to refresh an existing one) — a reuse choice in Step 2a skips Steps 3-5 entirely and jumps to Step 5a. So by the time Step 5 runs, overwriting is always the right move: if a file for this `<login>-<year>` already exists, overwrite it with the freshly-pulled data, and mention to the user that the prior cached pull for this year is being refreshed.

This skill ships a committed template at `references/example.json` with the full schema and realistic placeholder values. **Read that file first** to see the exact shape (field names, nesting, types) before writing this run's output — then write a new file at `output/<login>-<year>.json` with real values in that same shape. Never overwrite `references/example.json` itself; it's checked in with the skill and stays as the reference template across every run.

**The blob carries no free text.** wr4pped.dev renders published blobs into public pages, so every value has to be something it can check: a number, a boolean, a timestamp, an index, or an ID from a fixed list. The templates turn those into labels with a hardcoded map (`wr4ppedNormalize()` at the top of each template), so the skill never writes display text into the blob. The format:

- `kind`: `"github"`. `login`, `year`, `isWorkProfile`.
- **Instants are Unix seconds**: `generatedAt`, `firstCommitAt`, `lastCommitAt` (`null` when there were no commits). `timeZone` is the user's IANA time zone (for example `America/Denver`), which the dashboard uses to show those instants as the user's local time for every viewer. `generatedAt` and `timeZone` are both required. `generatedAt` is the current time in whole seconds, not milliseconds: `date +%s`, or `node -e 'console.log(Math.floor(Date.now()/1000))'`. Get `timeZone` from the machine: `node -e 'console.log(Intl.DateTimeFormat().resolvedOptions().timeZone)'`, or on macOS/Linux take the part of `readlink /etc/localtime` after `zoneinfo/` (that command prints a path such as `/var/db/timezone/zoneinfo/America/Denver`; write only `America/Denver`). Write a bare `Area/City` name, never a path: wr4pped.dev rejects anything that isn't a real IANA zone, and the templates fall back to UTC for a zone the browser doesn't know. Don't send a fixed GMT offset: one offset is wrong for half the year wherever DST applies.
- **Calendar days are indexes into the year**, 0 = January 1 (no time zone involved): `streaks.longest` / `streaks.longestGap` are `{days, start}`, `busiest.day` is `{day, count}`, `busiest.week` is `{start, count}`, and `busiest.month` is `{month, count}` with `month` 1–12. All of these are required, and none may be `null`, since wr4pped.dev rejects a blob missing any of them. When a run or window doesn't exist, write zeros instead: no day with contributions gives `streaks.longest` `{days: 0, start: 0}`; no zero-contribution day (the user contributed every day in range) gives `streaks.longestGap` `{days: 0, start: 0}`; no contributions at all gives `busiest.day` `{day: 0, count: 0}` and `busiest.month` `{month: 1, count: 0}`. When fewer than 7 days are in range (an early-January run of the current year), `busiest.week` is `{start: 0, count: <sum of every day in range>}`. A year with no contributions still has a real longest gap: the whole range, starting at 0.
- `calendar` is a plain array of daily contribution counts, one per day of the year in order (365 or 366 entries), with index 0 = January 1. Build it by date, not by position in 3a's flattened list: put each `contributionDays` entry at its day of the year (from its `date`), and drop any entry whose `date` falls outside `<YEAR>-01-01`..`<YEAR>-12-31` (3a's UTC `from`/`to` can pull in a day from the neighbouring year). Compute every index above (`streaks.*.start`, `busiest.day.day`, `busiest.week.start`) from the `date` the same way, so the heatmap and the tiles line up. wr4pped.dev refuses a blob whose array is any other length, so fill any day 3a didn't return (for example, the year isn't over yet) with `0`. Fill only this array, after Step 4's stats are computed, so future days don't count toward gaps or averages. `weekdayCounts` is 7 counts, index 0 = Sunday.
- `totals`, `averages` and `biggestCommit` are objects of numbers, as computed in Step 4. Write every ratio and share (`weekendRatio`, `deletionRatio`, `mergeRatio`, schedule `share`) as a 0–1 fraction, as in `example.json`, even where Step 4 describes it as a percentage: the templates format fractions as percentages.
- **Badges are enum IDs**, with the labels living in the templates:
  - `badges.workLifeBalance`: `{id, weekendRatio}`, `id` one of `wlb-warrior`, `weekend-opsec`, `side-quest-grinder`, `glutton-for-punishment`.
  - `badges.schedule`: `{id, share}`, `id` one of `night-owl`, `early-bird`, `day-bee` (the bucket is implied by the ID).
  - `badges.accountAge`: `{id}`, `id` one of `newborn`, `toddler`, `preteen`, `adolescent`, `teenager`, `adult`.
- `languages` (`{name, weight}`) uses GitHub's own language names (`primaryLanguage.name`). `weight` is the raw commit-count sum from Step 4, as in `example.json`, not a 0–1 share: the templates divide each weight by the total to get the percentages. `name` is required and can't be `null`, so leave out repos whose `primaryLanguage` is `null` (see Step 4's Languages).
- **No `methodologyNotes`.** The caveats from Steps 3–4 are fixed text that the templates add themselves, plus a "year still in progress" note when `generatedAt` falls on or before December 31 of the wrapped year. If a new stat needs a new caveat, add it to `wr4ppedNormalize()` (canonical copy: wr4pped-web `scripts/wr4pped-normalize.js`) and sync the templates in both repos, rather than writing text into the blob.

Treat the schema as living, not locked: add stats as they come up, as numbers (wr4pped.dev rejects any field it doesn't know that holds text), and once a field ships, update `references/example.json` to match and keep every later run consistent with it. A new field the dashboard should show also needs a template change in both this repo and wr4pped-web.

Older cached files in `output/` may predate this format (dates and labels as strings). Step 2a never reuses them (they hold co-author emails and free text); the next run refreshes and rewrites the file.

Include the Step 2b answer as a top-level `isWorkProfile` boolean, alongside `login`/`year`. `averages` and `biggestCommit` are required (zeros for a year with no commits), and each `languages` item needs `name` and `weight`. All the streak and weekend-ratio fields (`streaks.*`, `badges.workLifeBalance`) still get computed and written either way — `isWorkProfile` only tells the renderer in Step 7 what to do with them, it doesn't change what Step 3/4 collect.

**No repo or org names appear anywhere in this blob, by design** — `firstCommitAt`/`lastCommitAt` are bare timestamps (no repo), `biggestCommit` carries only `additions`/`deletions`/`total` (no `.repo`), and there is no `topRepos` field at all. Repo/org identity is used internally (Steps 3-4) to group commits and weight languages, but once that grouping work is done, the repo-name string itself is discarded rather than carried into the JSON — only the aggregated numbers (counts, lines, dates, language weights) get written. This means the blob is safe to share without any name-redaction step: there's nothing identifying left to redact. If a future stat seems to need a repo name for context, default to omitting it rather than adding one back — this was a deliberate simplification, not an oversight.

### 5a. Randomly pick a theme

This skill ships eleven complete, pre-built themes as literal template files in `references/templates/` (next to this `SKILL.md`):
- `references/templates/hackers.html` — green-on-black *Hackers* (1995) terminal look.
- `references/templates/arcade.html` — neon pixel-art arcade-cabinet look.
- `references/templates/nye.html` — New Year's Eve gold/champagne celebration look, with confetti bursts on tab taps and modal closes.
- `references/templates/geocities.html` — intentionally-garish late-90s personal-homepage pastiche (marquee, mismatched borders, mouse-trail sparkles, blinking text).
- `references/templates/github.html` — GitHub's own real dark-mode UI, lifted directly from its actual color tokens and contribution-graph scale. Calm and native-feeling by design — no glow/scanlines/confetti/motion theatrics like the showier themes.
- `references/templates/top8.html` — mid-2000s social-network profile: blue top bar, two-column profile with a "Contacting" box, blue interests tables, and a Top 8 of languages.
- `references/templates/classifieds.html` — bare-bones classified-ads site: white page, default serif type, blue links, every stat listed as a posting.
- `references/templates/upvote.html` — old link-aggregator front page: folder tabs, a ranked list of stat "posts" with vote arrows, and a sidebar.
- `references/templates/cosmos.html` — quiet 1997 hand-written homepage on a black starfield: centered Times text, bevelled tables, orb bullets.
- `references/templates/grid.html` — 2010-style neon sci-fi grid: black glass panels edged in white-cyan light lines, orange accents, a perspective grid floor.
- `references/templates/pizza.html` — mid-90s online pizza-ordering page in an early-90s browser window: orange banner with a drawn slice, blue option panels with checkbox columns, a black order box in yellow monospace.

All eleven are fully built, tested HTML files that read from the exact same data blob schema — there is no per-theme data difference, only presentation.

**Don't ask the user which theme to use.** Pick one at random yourself (equal odds across all eleven) after Step 5 writes the data blob and before Step 6 — the randomness is part of the fun of a "wrapped" reveal. Mention which theme got picked when you report back in Step 9, so the user isn't left guessing why their dashboard looks the way it does, but don't ask for a preference first and don't let the user veto the pick mid-run — if they want a different theme, that's a new invocation.

If a new theme is added later, add its filename to this random pool; nothing about Steps 1–5 or the pick-and-report pattern changes.

## Step 6: Load the design skill

Before touching the template file in Step 7:
- Load the `dataviz` skill — the existing templates already apply its chart-design method to the contribution heatmap and the split-bar visualizations; load this skill before making any *new* chart/visualization addition to a template, not for every run.

## Step 7: Fill the chosen template with the data blob

This step is **file substitution, not generation**: take the template file for the theme chosen in Step 5a (one of `references/templates/*.html`), read it, and replace its `__DATA__` placeholder (inside the `<script type="application/json" id="wrapped-data">` tag) with the full JSON content of Step 5's `output/<login>-<year>.json` file — minified or not, doesn't matter, just valid JSON. Nothing else in the template changes. Write the result straight to Step 8's path, not to a separate working file, so the only copy is the one Step 8 keeps.

The template's own script calls `wr4ppedNormalize()` on the data first, which expands the blob into the field names the prose below uses (`firstCommit.date`, `streaks.longest.startDate`, `weekdayDistribution`, `methodologyNotes`, badge labels like `"NIGHT OWL"` and so on). So the descriptions below refer to that expanded shape, not to the blob as written in Step 5.

Do **not** regenerate the HTML/CSS/JS from the prose description below on every run — that description exists to document what's already built into the template files (so a human or a future Claude session editing a template knows what it's supposed to do), not as instructions to re-derive the page from scratch each time. Only fall back to writing a template from this description if a template file is genuinely missing or corrupted; if that happens, save the regenerated result back to the appropriate `references/templates/*.html` path so future runs go back to simple substitution.

**When the user asks to change the dashboard's layout or content** (not just re-run it for a new year), edit the relevant `references/templates/*.html` file directly — all eleven templates share the same data-binding JS logic and DOM structure (only CSS/copy differ), so a structural change usually needs the same edit applied to every file to keep them in sync. Update the prose description below to match whatever you changed, so it stays accurate documentation.

---

What's already built into all eleven templates (for reference/documentation — see the file-substitution note above). This part — the content, structure, and data-binding — is **identical across all eleven template files**; only the CSS skin and a handful of copy strings differ, documented separately further below.

- **Content sections**, organized into three tabs (Overview / Contributions / Code) sharing one persistent header (banner + badge row) above them — each piece driven by its field in the Step 5 blob:
  - Header: `login`, `year`, and a theme-specific banner headline (see per-theme section below), plus the badge row (see below) — visible above all three tabs, not duplicated per tab.
  - **Badge row**, from `badges` — render as actual badge chips/icons, not plain text tiles, since these are meant to read as a flex, not a metric. Make each badge clickable/tappable: it opens a small modal listing every tier for that badge (name + threshold range), with the user's current tier visually marked (e.g. "◀ YOU") — this is what makes an opaque label like "WEEKEND OPSEC" legible without cluttering the badge itself with numbers.
    - `workLifeBalance.id` — **not gated**, on a work profile or otherwise. Unlike streaks, weekend ratio isn't structurally forced by a M–F schedule — someone on a work profile can still genuinely never touch code on weekends, or always be in there Saturday grinding, and that variation is exactly what this badge is meant to surface. Always render: `"WLB WARRIOR"` (0–5%) / `"WEEKEND OPSEC"` (5–10%) / `"SIDE QUEST GRINDER"` (10–20%) / `"GLUTTON FOR PUNISHMENT"` (20%+).
    - `schedule.id` — not gated (what hour of day someone commits isn't a weekly-schedule signal the same way), each paired with its glyph (emoji, inline SVG, or theme-appropriate icon art):
      - `"NIGHT OWL"` → owl glyph 🦉 (22:00–04:00 local)
      - `"EARLY BIRD"` → bird glyph 🐦 (05:00–09:00 local)
      - `"DAY BEE"` → bee glyph 🐝 (everything else)
    - `accountAge.id` — not gated. How old the account was at the end of the wrapped year (or on the generation date, for a year still in progress), as a fun life stage: `"NEWBORN"` 🍼 (0–1 yrs) / `"TODDLER"` 🧸 (2–5) / `"PRE-TEEN"` 🎒 (6–9) / `"ADOLESCENT"` 🛹 (10–13) / `"TEENAGER"` 🎧 (14–17) / `"ADULT"` 🎓 (18+). Only the tier is published, never the account's creation date.
  - **Overview tab** (in this order — headline numbers first, since they're the headline):
    1. Headline bento grid: a large hero tile for total contributions (span 2 cols × 2 rows), smaller 1×1 tiles for commits and PRs opened, then — **in this exact order** — repos forked this year (`totals.reposForked`), total comments (`totals.comments`), and reviews given (`totals.reviewsGiven`). All three of the latter are plain 1×1 tiles with just a number and label — no `.sub` caption, no review-to-PR ratio, no issues-opened count folded in anywhere on this tile. This tile used to be a wider 1-row-2-column stacked tile with three separate rows (reviews/ratio/issues); it's now a single 1×1 tile like its neighbors, and the ratio/issues numbers were dropped from the Overview tab entirely, not relocated — they aren't tracked as a visible stat elsewhere unless a later revision adds them back deliberately.
    2. Bookends: two small callouts from `firstCommit`/`lastCommit` (date only — no repo name) side by side.
    3. Biggest single commit: one callout from `biggestCommit` (additions/deletions only — no repo name) — good candidate for a theme-flavored warning/alert framing line (see per-theme copy below).
  - **Contributions tab** (section header reads "CONTRIBUTION LOG"; bento grid, varied shapes — see examples below):
    - **Streak tiles, from `streaks` — gate on `isWorkProfile`**: longest streak, streak-at-year-end, and longest gap only mean what they claim on an account with no fixed schedule. On a M–F work profile, a streak structurally caps near 5 days and "longest gap" is just the weekend repeating — showing them as if they were notable is misleading, not just uninteresting. If `isWorkProfile` is `true`, **omit the streak tiles entirely** rather than rendering them grayed-out or caveated. If `false`, render them as normal stat tiles.
    - 1×1 tiles: active days, active weeks, distinct organizations (`totals.distinctOrgs` — a plain count, free to compute from the repo list), peak day (count + date).
    - Stacked 1×1 tiles after organizations: **repos per active week** over **most repos in a week** (`averages.reposPerActiveWeek`, `totals.peakWeekRepos`), and **pull requests merged** over **issues closed** (`totals.pullRequestsMerged`, `totals.issuesClosed`). The repos tile gets a third row, **drive-by repos** (`totals.driveByRepos`, labeled as repos with one commit), only when it is above 0. Then **public gists** over **secret gists** (`totals.gistsPublic`, `totals.gistsSecret`). Then a 1×1 **repo storage (current)** tile, left out when `isWorkProfile` is true.
    - Averages tile (stacked, 1 row × 2 columns): **qualify every average by what it's an average of** — "AVG CONTRIBUTIONS / ACTIVE WEEK" and "AVG CONTRIBUTIONS / CALENDAR WEEK" from `averages.contributionsPerWeekActive`/`contributionsPerWeekAll`, never a bare "AVG / ACTIVE WEEK" that leaves the reader guessing what's being averaged.
    - Peak month tile: show the **month name** (e.g. "October"), not the raw `YYYY-MM` string from `busiest.month.name` — parse it and format it.
    - Peak week tile: **two-column layout** (count on one side, a human date range on the other, e.g. "Oct 10–16, 2025"), computed from `busiest.week.startDate` + 6 days — not a bare week-number or start-date label. Label the count side "PEAK WEEK CONTRIBUTIONS", not a bare "PEAK WEEK" (which leaves the reader guessing what's being counted — commits? contributions? something else).
    - **Weekday distribution**: same one-line split-bar treatment as the language breakdown, built from `weekdayDistribution` — 7 segments, one per day, each sized to that day's share of the week's total. Unlike the language bar (sorted by share, since ranking is the point there), **order these left to right as Sunday → Saturday**, matching calendar order — the point of this bar is to show the shape of a week, and that shape only reads correctly in calendar order, not sorted by size. Pair with a legend underneath (day name + percentage) exactly like the language legend. This replaces having a separate "busiest weekday" stat tile — the busiest day is simply the largest segment, visible directly in the bar.
    - Contribution heatmap: CSS grid of day cells from `calendar`, green intensity scaled by `count`, with an interactive readout (hover/tap a cell to show its date and count) rather than relying on a native tooltip alone.
  - **Code tab** (bento grid) — every tile here should be a genuinely *code*-shaped stat (what the code looked like, not account/repo metadata — `distinctRepos`/`newReposCreated`/`reposForked`/`followers` moved out of this tab; `distinctRepos` is still visible as the hero tile's sub-caption on Overview, and `reposForked` moved to the Overview bento per above):
    - Combined lines-added/removed tile: one continuous two-color split bar (`totals.linesAdded` vs `totals.linesRemoved`), with net lines and deletion ratio as a caption underneath.
    - 1×1 tiles: average commit size (amber hero styling works well here, from `averages.avgCommitSize`), **code velocity** (`averages.codeVelocity`, labeled as lines changed per active day — qualify the unit, don't just show a bare number), **merge vs. direct commits** (a stacked two-row tile: `totals.mergeCommits` and `totals.directCommits`, or fold `averages.mergeRatio` into a caption), and a 2-wide **cleanup commits** tile (`totals.cleanupCommits`). There's no top-language tile: the language bar below covers it.
  - Methodology footnotes: render every string in `methodologyNotes` as a small in-theme note near the relevant stat, or grouped in a collapsed accordion at the bottom (not always-visible text, which crowds the page) — this is where the reviews-approximation, default-branch-only, and similar caveats surface, not invented copy.
- **Motion**: tasteful only — e.g. typewriter-in on the title, a brief flicker/glitch on load. No continuous looping animation that would be distracting if the tab stays open.
- **Empty state** (zero contributions): if `totals.contributions` is 0, replace the stat tiles with an in-theme message (see per-theme copy below) rather than showing all-zero tiles or erroring.

All eleven templates are single self-contained pages: inline CSS/JS, Google Fonts as the only external resource (stylesheets only), phone-width layout (no horizontal scroll), and no inline event handlers (wr4pped.dev serves them under a nonce CSP). Most are dark; classifieds, upvote, top8 and pizza are light on purpose. Keep any template edit within those rules.

Also shared across all eleven templates: the Code tab closes with a language split bar, the same one-line bar + legend treatment as the weekday distribution. It shows the top five languages from `languages` by commit weight, with bar widths filling the bar and each legend entry giving that language's share of all commits. When there are more than five, the heading reads "Top 5 languages" with an "out of X total" subhead; otherwise just "Languages". There's no language badge or pie modal. (Pizza draws the same top five as a pie beside a checked list instead of a bar.)

### Per-theme skin (what differs between the eleven template files)

**`references/templates/hackers.html`** — green phosphor-on-black, *Hackers* (1995) terminal:
- Palette: near-black background (`#0a0e0a`/`#060a06`), phosphor green primary (`#00ff41`-family), monospace throughout (`"Share Tech Mono"`, `"VT323"`, system monospace fallback).
- CRT feel: subtle scanline overlay, soft `text-shadow` glow on headings/numbers.
- Banner headline: "4CC355 G24NT3D" (leetspeak for "ACCESS GRANTED"). Section headers styled like terminal output (`USER PROFILE: DECRYPTED`, `ACTIVITY LOG // <YEAR>`). Box-drawing characters (`┌─┐│└─┘`) for dividers.
- Biggest-commit callout framed as `WARNING: LARGE PAYLOAD DETECTED`.
- Empty state: `NO SIGNAL DETECTED — THE TERMINAL IS QUIET THIS YEAR`.
- Sign-off (Step 9): "4CC355 G24NT3D. STATS DECRYPTED. SESSION TERMINATED."

**`references/templates/arcade.html`** — neon pixel-art arcade cabinet:
- Palette: deep navy/purple background, neon pink/cyan/yellow accents.
- Typography: "Press Start 2P" (Google Font) for short labels/headers/badge text only; stat **numbers** use "Russo One" (Google Font) instead — Press Start 2P is too illegible at number sizes for multi-digit stats, so don't use it for any `.num`-equivalent value no matter how thematic it looks.
- Chrome: chunky 3-4px hard borders with drop shadows (not glow) — reads as cabinet/CRT-game UI.
- Banner headline: "HIGH SCORE!" with "INSERT COIN..." boot line. Badges framed as achievement unlocks. Heatmap relabeled "SCORE GRID" with cells described in "pts" in the readout.
- Biggest-commit callout framed as `!! BOSS COMMIT !!`.
- Empty state: an arcade-appropriate "no coins yet" / zero-score framing consistent with the above.
- Sign-off (Step 9): "GAME OVER" framing, consistent with the "HIGH SCORE!" banner.

**`references/templates/nye.html`** — gold/champagne New Year's Eve celebration:
- Palette: deep navy-to-black gradient background, gold/champagne/silver/rose accents, elegant serif display type ("Playfair Display") for numbers/headings.
- **Confetti**: a lightweight canvas particle-burst engine fires on two interactions only — tapping a tab, and closing any badge modal (via the close button, clicking outside, or Escape). It does **not** fire from tapping tiles, badges themselves (opening a modal), bookends, or repo rows — keep it scoped to those two "moment of transition" triggers if you touch this theme, rather than wiring it onto every tappable element.
- Banner headline: "HAPPY NEW YEAR!" Bookends framed as "FIRST TOAST" / "LAST TOAST". Biggest-commit callout framed as "✨ THE BIG ONE ✨".
- Empty state: a quiet "here's to a brighter one ahead" framing, no confetti (there's nothing to celebrate).
- Sign-off (Step 9): "Here's to next year." framing.

**`references/templates/geocities.html`** — intentionally-garish late-90s personal homepage:
- Palette: navy tiled/striped background (CSS `repeating-linear-gradient`, not an image), clashing fonts (Comic Sans body, Times New Roman headings/dates, Courier New for "technical" numbers).
- Panels (tiles, badges, bookends, accordion) are **transparent** against the striped background — this was a deliberate revision after the first pass used solid white/gray cards and it read as too stark/glaring. Stat text and labels use light colors (cyan/yellow/lime tokens) to stay legible against the dark tiled background; don't revert panels to an opaque light fill. The **badge-tier modals keep a white background with dark text** — that's a deliberate exception (a focused popup reads better opaque), not an oversight to "fix" into transparency.
- Chrome: deliberately **inconsistent** borders — tiles cycle through 5 different border treatments (ridge/dotted/double/groove/none+box-shadow) via `:nth-of-type`, badges each get a different border style — this randomness is the point, don't make it consistent.
- Marquee scrolling banner text, a CSS-faked "UNDER CONSTRUCTION" banner with a bouncing 🚧, a deterministic (not random-per-reload) "hit counter" derived from the real stats, a webring-style footer, and a mouse-trail sparkle-emoji cursor effect (desktop/mouse only, skips touch, respects `prefers-reduced-motion`).
- Sign-off (Step 9): "★ THANKS FOR STOPPING BY ★" / webring framing.

**`references/templates/github.html`** — GitHub's own real dark-mode UI:
- Palette: GitHub's actual dark-theme tokens (`#0d1117` background, `#161b22` panels, `#30363d` borders, `#58a6ff` accent blue, `#3fb950` success green, `#f85149` danger red, `#d29922` attention amber) and GitHub's real 5-step contribution-graph green scale for the heatmap, not an invented palette.
- Typography: system UI font stack (`-apple-system`/Segoe UI/Helvetica) for body text, "JetBrains Mono" (Google Font) for stat numbers — matches how GitHub's own UI actually mixes fonts.
- Chrome: rounded 8-10px corners, subtle 1px borders, GitHub-style status pill, underline-style tab nav. **Deliberately calm** — no glow, scanlines, shadows-as-theatrics, or confetti. This is the one theme that should look boringly native, as a contrast to the other themes' stylization; resist the urge to add visual flair here even if it feels sparse next to the others.
- Banner headline: "Your year in review." Sentence-case copy throughout (not the all-caps/leetspeak/pixel-font voice of the other themes) — section headers read "Headline numbers," "Contribution graph," etc.
- Biggest-commit callout framed plainly as "Largest commit" with an amber left-border accent, no alarm language.
- Empty state: a plain "No contributions were recorded for this year." — no themed flourish, consistent with the rest of this theme's restraint.
- Sign-off (Step 9): "Your contribution graph, decoded." — still sentence-case, still understated.

The next six are style homages to recognizable corners of the old web and film. They recreate a look with original CSS only: no real logos, mascots, artwork or copied site assets, and their names are neutral on purpose (they show publicly on wr4pped.dev). Keep it that way when editing them.

**`references/templates/top8.html`** — mid-2000s social-network profile:
- Palette: dark-blue top bar (`#003399`), light-blue nav, blue box headers (`#6699cc`), interests-table cells (`#b1d0f0` labels, `#d5e8fb` values), orange section bars (`#ffcc99`/`#ff6600`), on a glittery pink-striped "customized" background. Tiny Verdana throughout.
- Layout: two columns (photo card with the login's initial, a fake music player, a "Contacting" box holding the badges, a details table on the left; an "in your extended network" box and the tab panels on the right). Stat tiles render as rows of a two-column interests table, and the overview adds a **Top 8** of languages (from `languages`) plus the bookends as "Friends Comments".
- Empty state: a plain profile box, "Check back soon!"
- Sign-off (Step 9): "Thanks for the add!!"

**`references/templates/classifieds.html`** — bare-bones classified-ads site:
- Palette: white page, Times, blue/purple underlined links, grey category bars. No shadows, rounded corners or motion.
- Layout: breadcrumb header (`wr4pped list > login > github > year`), badges as the three category boxes, bracketed text tabs, and every stat tile as one posting line (☆ date, number, linked label). Methodology is the "posting guidelines".
- Empty state: "no results".
- Sign-off (Step 9): "posted."

**`references/templates/upvote.html`** — old link-aggregator front page:
- Palette: white page, pale-blue header (`#cee3f8`/`#5f99cf`), blue link titles, orange-red (`#ff4500`) upvotes. Small Verdana.
- Layout: grey user bar, header with folder tabs (overview is "hot") and the login's "karma", a stickied self-post banner, a ranked list where each stat tile is a post (number = score between vote arrows, label = title, plus a "submitted by" tagline), bookends as comments, and a sidebar with the badges as user flair.
- Empty state: "there doesn't seem to be anything here".
- Sign-off (Step 9): "Upvoted."

**`references/templates/cosmos.html`** — quiet 1997 starfield homepage:
- Palette: black CSS starfield (plus a slow twinkle layer, off under `prefers-reduced-motion`), white Times text, yellow and red headings, bright underlined links, bevelled grey borders, grooved rules and glossy orb bullets. Calm, no marquees or blinking (that's geocities' job).
- Banner headline: "The Year In Code". Bookends framed as "transmissions"; the heatmap is a "Star Chart" of round cells. Keep it to the visual web aesthetic only.
- Empty state: "No Signal Yet".
- Sign-off (Step 9): "This page is best viewed with any browser."

**`references/templates/grid.html`** — 2010-style neon sci-fi grid:
- Palette: black with white-cyan light lines (`#5fdcff`/`#e9fdff`), orange (`#ff8a1f`) for removed lines, the current tier and the biggest commit. "Orbitron" (Google Font) for headings and numbers, "Rajdhani" for body text.
- Chrome: glass panels with HUD corner brackets, a spinning disc in the banner with a light trail along its edge, and a fixed perspective grid floor (all motion off under `prefers-reduced-motion`).
- Banner headline: "Year on the grid". Empty state: "No signal".
- Sign-off (Step 9): "End of transmission."

**`references/templates/pizza.html`** — mid-90s online pizza-ordering page:
- Palette: royal-blue desktop, a navy title bar and grey bevelled toolbar (early-90s browser window), a lavender page, an orange-to-red banner, royal-blue option panels (`#1c2bb3`) with yellow-green serif headings, red X checkmarks, and a black order box in yellow monospace. "Fraunces" (Google Font) for headings, a rounded sans for body text, Courier for the order box.
- Layout: banner titled "Wr4pped.Net" with a drawn CSS/SVG pizza slice, then two columns. Left: the badges as "Select a ..." option panels listing every tier with a checkbox column, the current tier checked. Right: bevelled tab buttons over blue menu panels where every stat is a checked menu item and total contributions is the headline line. The Code tab's languages are the "Toppings": a pie of the top five plus a checked list. Bookends and the largest commit fill a "delivery details" form framed by slices. The toolbar, "Send Order Now!" and "Done" buttons are decorative.
- Empty state: "No orders yet".
- Sign-off (Step 9): "Your order is on its way!"

## Step 8: Save the dashboard locally

Write the filled template from Step 7 to `<this skill's base directory>/output/<login>-<year>.html` — the same gitignored `output/` directory Step 5 writes the data blob to, never a relative `output/` under the current working directory — overwriting any earlier file for the same login and year. This file is the local copy of the dashboard: the user opens it in a browser.

Don't publish it anywhere else. In particular, don't create a Claude artifact (no `Artifact` tool, no artifact or page-publishing connector), even if one is available in this session: the shareable copy is the `wr4pped.dev` link from Step 10, and nothing else should put the dashboard online.

## Step 9: Report back

Give the user the absolute path to the local HTML file (as a `file://` URL they can open) with a short sign-off in the chosen theme's voice (see the per-theme skin notes above — e.g. "4CC355 G24NT3D. STATS DECRYPTED. SESSION TERMINATED." for Hackers, "GAME OVER" for Arcade, "Here's to next year." for NYE, "★ THANKS FOR STOPPING BY ★" for Geocities, "Your contribution graph, decoded." for GitHub, "End of transmission." for Grid, "Your order is on its way!" for Pizza), and mention which theme was randomly picked so the user knows why the dashboard looks the way it does. Keep it brief — one or two lines, not a recap of every stat already on the dashboard.

## Step 10: Publish to wr4pped.dev

Once the local dashboard is done (Step 9 reported), go straight on to publishing it as a shareable `wr4pped.dev` link: tell the user in one line ("Publishing to wr4pped.dev…") and run the `publish` skill's full flow with kind `github` and this run's year, as if invoked as `/wr4pped:publish github <year>`. Don't ask first. The `publish` skill handles identity, skips the upload when this year's data hasn't changed since its last publish, and reports the link itself, so don't add a second sign-off.

Skip this step when:

- **The `publish` skill started this run** (its Step 3 runs this skill when data is missing). It publishes once this run finishes, so publishing here would do it twice.
- **The user asked to keep it local** in the invocation or during the run (for example "don't publish", "local only", "just the local file"). Mention in one line that they can publish later with `/wr4pped:publish github <year>`.
- **The `publish` skill isn't installed next to this one**: there's no `<this skill's base directory>/../publish/SKILL.md` (e.g. only `github` was installed with `npx skills add ... --skill github`), or there is one but it isn't wr4pped's (its front matter doesn't have `name: publish`, or its `description` doesn't mention `/wr4pped:publish`). With `npx skills` every installed skill is a sibling directory, so an unrelated skill named `publish` must never be run here. Mention in one line that installing it (`npx skills add DrewAPicture/wr4pped --skill publish`, or the whole plugin) gives a shareable `wr4pped.dev` link.
- **This run's data isn't a github.com account's.** wr4pped.dev proves identity on github.com, and the `publish` skill looks for `output/<github.com login>-<year>.json`. Run both of these:

  ```
  gh api user --jq .html_url
  gh api --hostname github.com user --jq .login
  ```

  The first goes to the same host as Step 2's calls (no `--hostname`), so it shows where this run's data came from. Skip publishing, and say in one line that only github.com activity can be published to wr4pped.dev, if the first doesn't print `https://github.com/<Step 2's login>` (ignoring case; for example `GH_HOST` points `gh` at a GitHub Enterprise server, which can hold the same login as github.com), if the second prints a different login than Step 2's (ignoring case), or if either command fails.

A failed publish doesn't undo anything above: the local HTML file and the cached data blob stay as they are, and the user can retry with `/wr4pped:publish github <year>`.
