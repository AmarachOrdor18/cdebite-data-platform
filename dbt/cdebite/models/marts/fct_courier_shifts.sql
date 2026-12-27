-- One row per shift: what it cost and how much work it carried
select
    shifts.shift_id,
    shifts.courier_id,
    shifts.city,
    shifts.vehicle_type,
    shifts.shift_start_at,
    shifts.shift_end_at,
    shifts.shift_hours,
    shifts.shift_base_cost,
    count(orders.order_id) as delivered_orders,
    coalesce(sum(orders.peak_bonus_cost), 0) as peak_bonus_cost,
    round(count(orders.order_id) / nullif(shifts.shift_hours, 0), 2) as orders_per_hour
from {{ ref('stg_courier_shifts') }} as shifts
left join {{ ref('int_order_courier_cost') }} as orders on shifts.shift_id = orders.shift_id
group by 1, 2, 3, 4, 5, 6, 7, 8
