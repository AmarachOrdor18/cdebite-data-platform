select
    to_number(to_char(date_day, 'YYYYMMDD')) as date_key,
    date_day,
    year(date_day) as year,
    month(date_day) as month,
    monthname(date_day) as month_name,
    dayofweekiso(date_day) as day_of_week,
    dayname(date_day) as day_name,
    dayofweekiso(date_day) in (6, 7) as is_weekend
from (
    select dateadd('day', row_number() over (order by seq4()) - 1, '2026-01-01'::date) as date_day
    from table(generator(rowcount => 730))
)
