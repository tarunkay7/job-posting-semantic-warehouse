-- Grain: one row per job_id (the most recent scrape of that job).
-- Dropped: rows with NULL job_id (~6k, 0.9%) - no key to dedupe on, and
-- they can't join to job skills. They remain in stg_job_postings.
-- Not kept: scrape count and every search_term a job matched.
select *
from {{ ref('stg_job_postings') }}
where job_id is not null
qualify row_number() over (
    partition by job_id
    order by search_date desc, search_time desc, search_term  -- search_term: tie-break so reruns are identical
) = 1
