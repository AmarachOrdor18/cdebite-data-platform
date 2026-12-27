-- What the courier's phone saw during each order
select
    order_id,
    count(*) as gps_pings,
    round(avg(speed_kmh), 2) as avg_speed_kmh,
    round(100.0 * count_if(speed_kmh < 2) / nullif(count(speed_kmh), 0), 2) as pct_time_standing_still
from {{ ref('stg_gps_pings') }}
where order_id is not null
    and is_valid_location
group by order_id
