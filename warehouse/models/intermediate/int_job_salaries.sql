-- Grain: one row per job_id with a plausible, convertible salary (from int_job_postings_deduped).
-- Parses text like '€50K–€60K a year' into numbers, a currency and a yearly equivalent.
-- Assumptions (business rules): no prefix = USD; hour = 2080/yr, day = 260, week = 52, month = 12.
-- usd_rate in the seed is a rough fixed approximation, so *_usd columns are ballpark only.
with salaries as (

    select job_id, job_salary_raw
    from {{ ref('int_job_postings_deduped') }}
    where job_salary_raw is not null

),

parsed as (

    select
        job_id,
        job_salary_raw,
        -- text before the first digit: '£', 'SGD', 'CA$'... ('(none)' when absent)
        coalesce(nullif(trim(regexp_extract(job_salary_raw, '^([^0-9]*)', 1)), ''), '(none)') as currency_prefix,
        -- first amount and its K/M/B/T suffix
        regexp_extract(job_salary_raw, '^[^0-9]*([0-9][0-9,.]*)', 1) as min_num,
        regexp_extract(job_salary_raw, '^[^0-9]*[0-9][0-9,.]*([KMBT]?)', 1) as min_suffix,
        -- second amount, if it's a range ('–' is an en dash, not a hyphen)
        regexp_extract(job_salary_raw, '[–-][^0-9]*([0-9][0-9,.]*)', 1) as max_num,
        regexp_extract(job_salary_raw, '[–-][^0-9]*[0-9][0-9,.]*([KMBT]?)', 1) as max_suffix,
        regexp_extract(job_salary_raw, '(hour|day|week|month|year)\s*$', 1) as salary_period
    from salaries

),

amounts as (

    select
        *,
        try_cast(replace(min_num, ',', '') as double)
            * case min_suffix when 'K' then 1e3 when 'M' then 1e6 when 'B' then 1e9 when 'T' then 1e12 else 1 end
            as salary_min,
        -- single value (no range): max = min
        coalesce(
            try_cast(replace(nullif(max_num, ''), ',', '') as double)
                * case max_suffix when 'K' then 1e3 when 'M' then 1e6 when 'B' then 1e9 when 'T' then 1e12 else 1 end,
            try_cast(replace(min_num, ',', '') as double)
                * case min_suffix when 'K' then 1e3 when 'M' then 1e6 when 'B' then 1e9 when 'T' then 1e12 else 1 end
        ) as salary_max,
        case salary_period when 'hour' then 2080 when 'day' then 260 when 'week' then 52 when 'month' then 12 when 'year' then 1 end
            as periods_per_year
    from parsed

),

final as (

    select
        a.job_id,
        a.job_salary_raw,
        c.currency_code as salary_currency,
        a.salary_period,
        a.salary_min,
        a.salary_max,
        a.salary_min * a.periods_per_year as salary_yearly_min,
        a.salary_max * a.periods_per_year as salary_yearly_max,
        a.salary_min * a.periods_per_year * c.usd_rate as salary_yearly_min_usd,
        a.salary_max * a.periods_per_year * c.usd_rate as salary_yearly_max_usd
    from amounts a
    left join {{ ref('currency_prefixes') }} c on a.currency_prefix = c.prefix

)

select *
from final
-- Keep only usable salaries: drops junk like '£690T a year' and ₹ amounts under $1k/yr
-- (likely monthly pay mislabeled as yearly), plus rows with no USD rate (NULL fails the test).
where salary_yearly_max_usd between 1000 and 5000000
