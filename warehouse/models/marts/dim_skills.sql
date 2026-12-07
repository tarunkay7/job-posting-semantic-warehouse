-- Grain: one row per skill (skill_id), from the curated skill_categories seed.
select
    skill_id,
    display_name as skill_name,
    category,
    subcategory
from {{ ref('skill_categories') }}
