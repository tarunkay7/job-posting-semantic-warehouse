-- Grain: one row per calendar day, 2025-06-01 to 2026-06-30.
-- Starts in June because jobs posted before scraping began (2025-07-01) were
-- still listed in July. Widen the range if the data is extended.
select
    cast(date_day as date) as date_day,
    year(date_day) as year,
    quarter(date_day) as quarter,
    month(date_day) as month,
    monthname(date_day) as month_name,
    date_trunc('month', date_day)::date as month_start,
    dayname(date_day) as day_name,
    isodow(date_day) in (6, 7) as is_weekend
from generate_series(date '2025-06-01', date '2026-06-30', interval 1 day) as t(date_day)
