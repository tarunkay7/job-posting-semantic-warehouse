# Job Posting Semantic Warehouse

A dbt + DuckDB warehouse that turns a year of messy scraped job postings into a tested star schema, with a
**MetricFlow semantic layer** on top so every metric (job count, remote share, median salary, ...) is defined once.

## Problem

The raw data (843k scrape rows, Jul 2025 - Jun 2026: Data Analyst / Engineer / Scientist searches) can't be
queried as-is: **18% of rows are failed scrapes**, the same job appears across many scrapes, salary and "posted"
date are free text (`₹900K–₹1.2M a year`, `11 days ago`), and skills carry several spellings per skill.
Two analysts counting "jobs" would get different numbers. The goal: **one trusted definition per number**,
verifiable by tests, queryable by slicing (by month, skill, company, remote).

Dataset and course: [lukebarousse/dbt_Analytics_Engineering_Course](https://github.com/lukebarousse/dbt_Analytics_Engineering_Course).

## Architecture

```
raw parquet -> staging (clean) -> intermediate (dedupe, parse) -> marts (star schema) -> MetricFlow metrics
```

## Transformations applied

| Layer | Model | What it does |
|---|---|---|
| staging | `stg_job_postings` | Drops 151k failed scrapes (`error` is NULL on good rows, not `false`); renames; `NULL` remote flag -> `false`; turns `"11 days ago"` into a date from the scrape timestamp (UTC) |
| staging | `stg_job_skills` | Lowercases and trims skill names |
| intermediate | `int_job_postings_deduped` | 691,950 scrapes -> **491,140 jobs**: keeps the latest scrape per `job_id` (`row_number()` + `qualify`); drops 6k rows with no `job_id` |
| intermediate | `int_job_skills_deduped` | Collapses spelling aliases (`pubsub` / `google pub/sub` -> one `skill_id`) to one row per job and skill; joins the skill-category seed |
| intermediate | `int_job_salaries` | Parses salary text into currency, period, min/max (K/M suffixes), yearly and approximate USD; drops implausible values |
| marts | `fct_job_postings`, `fct_job_skills` | Facts at one row per job / per (job, skill) |
| marts | `dim_companies`, `dim_skills`, `dim_date` | Company key is the lowercased name (65,970 spellings -> 63,497 companies); date table doubles as the MetricFlow time spine |
| seeds | `skill_categories`, `currency_prefixes` | Lookups: skill categories, and currency symbol -> ISO code + rough USD rate |

**Quality:** 50 dbt tests (grain `unique`/`not_null`, `relationships` between facts and dimensions, `accepted_values` on salary period).

**Metrics** (in `warehouse/models/marts/_marts__models.yml`): `job_count`, `remote_job_count`, `remote_job_share`,
`skill_mentions`, `median_salary_usd`, `average_salary_usd`, `median_salary_by_skill_usd`.

## Run it

Needs [uv](https://docs.astral.sh/uv/) and the GitHub CLI (`gh auth login`).

```bash
uv sync
uv run scripts/fetch_raw_data.py          # parquet files -> data/raw/ (not committed)
```

Add a dbt profile at `~/.dbt/profiles.yml` (not committed):

```yaml
warehouse:
  target: dev
  outputs:
    dev:
      type: duckdb
      path: "../data/warehouse/job_market.duckdb"
      threads: 4
```

```bash
mkdir -p data/warehouse && cd warehouse
uv run dbt deps && uv run dbt seed && uv run dbt build     # models + tests
export DBT_PROFILES_DIR=$HOME/.dbt                          # mf doesn't look in ~/.dbt by itself
uv run mf query --metrics job_count --group-by metric_time__month
uv run mf query --metrics skill_mentions,median_salary_by_skill_usd --group-by skill__skill_name --order -skill_mentions --limit 10
```

## What I learned

- **Look at the data before writing the fix.** `error` is `NULL` (not `false`) on good rows, so `where not error` silently deletes everything.
- **`select distinct` doesn't dedupe** when rows differ in any column (scrape date). The duplicates in the skills table weren't repeat scrapes at all but alias spellings; I only found that by tracing one example.
- **Staging stays mechanical; judgment calls live in intermediate** (which duplicate to keep, which rows to drop). That keeps lineage honest.
- **Dates need a timezone decision.** Subtracting "5 hours" from a *date* rolls back a day; I caught it by working a real row, then used the scrape timestamp in UTC.
- **A left join plus a `not_null` test beats an inner join** that drops unmatched rows silently.
- **MetricFlow specifics:** use the latest YAML spec (`semantic_model:` on the model, metrics on the model); every metric needs a time dimension; `mf validate-configs` passed while a real query still failed; MetricFlow can't hop through a bridge table.
- **Passing tests aren't correctness.** Several bugs (the remote NULLs, the date shift) passed tests and only showed up when I checked numbers by hand.

## Tradeoffs and limitations

- **Latest scrape per job** keeps the current state but loses scrape history and which search terms matched.
- **Dropped, not invented:** jobs with no `job_id` (0.9%) are removed rather than given made-up ids that could never join to skills.
- **Company key = normalized name**, not a surrogate hash: simpler and readable, but `Meta` and `Meta Platforms` stay separate. Job boards (e.g. "Jobs via Dice") appear as companies.
- **Salary is ballpark.** Only ~23% of jobs list pay; currency rates are fixed approximations in a seed (a dated rates table from an API would be the proper fix); no currency symbol is assumed USD; amounts outside $1k-$5M/yr are dropped (many look like monthly pay labeled yearly). Prefer the median.
- **Posted dates are approximate** ("11 days ago" resolved against scrape time); ~0.9% of jobs have none.
- **Denormalized on purpose:** `fct_job_skills` carries the posted date and salary so skill metrics can be sliced.
- **Local only:** DuckDB with views for staging/intermediate and tables for marts. Metrics are queried through the `mf` CLI; no hosted semantic layer or BI tool.
