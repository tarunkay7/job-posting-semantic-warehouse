-- Grain: one row per job posting (job_id), as of its most recent scrape.
-- Company attributes live in dim_companies (join on company_key); skills live in
-- their own fact/bridge table because one job has many skills (joining them
-- here would break the grain).
-- Salary columns come from int_job_salaries (left join, at most one row per job):
-- NULL when the job lists no salary or only an implausible one.
select
    p.job_id,
    p.job_posted_date,
    p.search_date as last_seen_date,
    p.job_title,
    lower(trim(p.company_name)) as company_key,  -- same key as dim_companies
    p.job_location,
    p.job_via,
    p.job_schedule_type,
    p.is_remote,
    p.job_salary_raw,
    s.salary_currency,
    s.salary_period,
    -- midpoint of the range, as a rough yearly USD figure (see seed note: rates are approximate)
    (s.salary_yearly_min_usd + s.salary_yearly_max_usd) / 2 as salary_yearly_mid_usd
from {{ ref('int_job_postings_deduped') }} p
left join {{ ref('int_job_salaries') }} s using (job_id)
