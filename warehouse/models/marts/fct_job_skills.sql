-- Grain: one row per (job_id, skill_id): "this job requires this skill".
-- Bridge between fct_job_postings and dim_skills (a job has many skills).
-- job_posted_date and salary_yearly_mid_usd are carried over so skill metrics have
-- a time dimension and can be sliced by pay (MetricFlow can't hop through this bridge).
select
    s.job_id,
    s.skill_id,
    p.job_posted_date,
    p.salary_yearly_mid_usd
from {{ ref('int_job_skills_deduped') }} s
inner join {{ ref('fct_job_postings') }} p using (job_id)  -- every skill job exists in postings (tested)
