select 
job_id,
skill_id,
lower(trim(skill_keyword)) as skill_name

from 
{{source('raw','raw_job_skills')}}