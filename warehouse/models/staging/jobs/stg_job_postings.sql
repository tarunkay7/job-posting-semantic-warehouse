with source as (

    select * from {{ source('raw', 'raw_job_postings') }}
    where error is null  -- error is true on failed scrapes, NULL on good rows

),

parsed as (

    select
        *,
        -- "11 days ago" -> n = 11, unit = 'day'
        try_cast(regexp_extract(job_posted_at, '^(\d+)', 1) as integer) as posted_n,
        regexp_extract(job_posted_at, '^\d+ (minute|hour|day|month)', 1) as posted_unit
    from source

)

select
    job_id,
    job_title,
    company_name,
    job_location,
    job_via,
    job_schedule_type,
    coalesce(job_work_from_home, false) as is_remote,  -- source is true or NULL; NULL means not flagged remote
    job_salary as job_salary_raw,  -- text for now, parsed later
    search_date,
    search_time,
    search_term,
    search_location,
    -- approximate posting date: scrape time (UTC, same basis as search_date)
    -- minus the relative age. Using the timestamp, not the date, so "5 hours ago"
    -- doesn't wrongly roll back to the previous day.
    cast(
        timezone('UTC', search_time) - case posted_unit
            when 'minute' then to_minutes(posted_n)
            when 'hour'   then to_hours(posted_n)
            when 'day'    then to_days(posted_n)
            when 'month'  then to_months(posted_n)
        end
    as date) as job_posted_date
from parsed
