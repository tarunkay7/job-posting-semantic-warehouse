

select distinct
    stjs.job_id,
    stjs.skill_id,
    sc.display_name,
    sc.category,
    sc.subcategory
from {{ref('stg_job_skills')}} stjs
left join {{ref('skill_categories')}} sc
on stjs.skill_id = sc.skill_id


