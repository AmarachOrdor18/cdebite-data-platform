-- Question 2b: were enough couriers working when the orders came in? One row per city and hour.
with orders as (
    select
        city,
        date_trunc('hour', placed_at) as hour_start,
        count(*) as orders,
        count_if(is_late) as late_orders,
        count_if(is_cancelled) as cancelled_orders
    from {{ ref('fct_orders') }}
    where city is not null
    group by 1, 2
)

select
    orders.city,
    orders.hour_start,
    orders.orders,
    orders.late_orders,
    orders.cancelled_orders,
    count(distinct shifts.courier_id) as couriers_on_shift,
    round(orders.orders / nullif(count(distinct shifts.courier_id), 0), 2) as orders_per_courier,
    count(distinct shifts.courier_id) = 0 as is_coverage_gap
from orders
left join {{ ref('stg_courier_shifts') }} as shifts
    on orders.city = shifts.city
    and shifts.shift_start_at < dateadd('hour', 1, orders.hour_start)
    and shifts.shift_end_at > orders.hour_start
group by 1, 2, 3, 4, 5
