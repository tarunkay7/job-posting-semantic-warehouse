-- Grain: one row per company. company_key is the normalized (lowercased, trimmed) name.
-- Known limit: fixes spelling/case variants only ("Deloitte" = "DELOITTE"),
-- not different names for one company ("Meta" vs "Meta Platforms").
select
    lower(trim(company_name)) as company_key,
    company_name  -- display name: the most common spelling
from {{ ref('int_job_postings_deduped') }}
group by 1, company_name
qualify row_number() over (
    partition by company_key
    order by count(*) desc, company_name  -- company_name breaks ties so reruns match
) = 1
