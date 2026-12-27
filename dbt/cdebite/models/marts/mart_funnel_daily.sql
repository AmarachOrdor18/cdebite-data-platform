-- Question 3b: where do people leave between opening the app and ordering?
-- A session that reached step 4 also counts for steps 1 to 3, even if an event was lost.
with sessions as (
    select
        session_id,
        min(event_date) as session_date,
        max(city) as city,
        max(device_platform) as device_platform,
        max(funnel_step) as furthest_step
    from {{ ref('fct_app_events') }}
    where session_id is not null
        and funnel_step is not null
    group by session_id
)

select
    session_date,
    city,
    device_platform,
    count(*) as opened_app,
    count_if(furthest_step >= 2) as viewed_restaurant,
    count_if(furthest_step >= 3) as added_to_cart,
    count_if(furthest_step >= 4) as started_checkout,
    count_if(furthest_step >= 5) as placed_order,
    round(100.0 * count_if(furthest_step >= 5) / count(*), 2) as conversion_pct
from sessions
group by 1, 2, 3
