-- Finds the shift each delivered order belongs to and shares the shift's cost
-- equally between the orders delivered in it. The bonus is paid on peak-hour orders.
with matched as (
    select
        orders.order_id,
        shifts.shift_id,
        shifts.shift_base_cost,
        case when {{ is_peak('orders.placed_at') }} then shifts.peak_bonus_per_order else 0 end
            as peak_bonus_cost
    from {{ ref('stg_orders') }} as orders
    inner join {{ ref('stg_courier_shifts') }} as shifts
        on orders.courier_id = shifts.courier_id
        and coalesce(orders.picked_up_at, orders.placed_at) >= shifts.shift_start_at
        and coalesce(orders.picked_up_at, orders.placed_at) < shifts.shift_end_at
    where orders.is_delivered
    qualify row_number() over (
        partition by orders.order_id order by shifts.shift_start_at desc, shifts.shift_id
    ) = 1
)

select
    order_id,
    shift_id,
    round(shift_base_cost / count(*) over (partition by shift_id), 4) as shift_cost_share,
    peak_bonus_cost
from matched
