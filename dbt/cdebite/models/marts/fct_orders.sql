-- One row per order: the money and the timing.
-- Rebuilt in full each run on purpose. A refund or a contract change that arrives late
-- changes the margin of an old order, and an incremental model would miss it.
with joined as (
    select
        orders.*,
        restaurants.city,
        restaurants.cuisine_type,
        restaurants.avg_prep_time_mins,
        contracts.contract_id,
        contracts.commission_pct,
        payments.payment_method,
        coalesce(payments.payment_attempts, 0) as payment_attempts,
        coalesce(payments.failed_attempts, 0) as failed_payment_attempts,
        coalesce(payments.amount_paid, 0) as amount_paid,
        coalesce(refunds.approved_refund_amount, 0) as approved_refund_amount,
        coalesce(refunds.pending_refund_amount, 0) as pending_refund_amount,
        refunds.refund_reason,
        courier_cost.shift_id,
        coalesce(courier_cost.shift_cost_share, 0) as shift_cost_share,
        coalesce(courier_cost.peak_bonus_cost, 0) as peak_bonus_cost,
        gps.avg_speed_kmh,
        gps.pct_time_standing_still,
        promos.promo_code is not null
            and orders.placed_at::date between promos.start_date and promos.end_date
            and promos.target_city in ('All', restaurants.city)
            and orders.subtotal_amount >= promos.min_order_subtotal as is_promo_within_rules,
        {{ is_peak('orders.placed_at') }} as is_peak_hour,
        {{ minutes_between('orders.placed_at', 'orders.preparing_at') }} as acceptance_mins,
        {{ minutes_between('orders.preparing_at', 'orders.picked_up_at') }} as prep_mins,
        {{ minutes_between('orders.picked_up_at', 'orders.delivered_at') }} as transit_mins,
        {{ minutes_between('orders.placed_at', 'orders.delivered_at') }} as total_mins
    from {{ ref('stg_orders') }} as orders
    left join {{ ref('stg_restaurants') }} as restaurants
        on orders.restaurant_id = restaurants.restaurant_id
    left join {{ ref('stg_commission_contracts') }} as contracts
        on orders.restaurant_id = contracts.restaurant_id
        and orders.placed_at::date between contracts.effective_from and contracts.effective_to
    left join {{ ref('int_order_payments') }} as payments on orders.order_id = payments.order_id
    left join {{ ref('int_order_refunds') }} as refunds on orders.order_id = refunds.order_id
    left join {{ ref('int_order_courier_cost') }} as courier_cost
        on orders.order_id = courier_cost.order_id
    left join {{ ref('int_order_gps') }} as gps on orders.order_id = gps.order_id
    left join {{ ref('stg_marketing_promos') }} as promos on orders.promo_code = promos.promo_code
),

calculated as (
    select
        *,
        round(subtotal_amount * commission_pct / 100, 2) as commission_revenue,
        coalesce(is_delivered and total_mins > {{ var('late_after_mins') }}, false) as is_late,
        greatest(coalesce(acceptance_mins, 0) - {{ var('acceptance_limit_mins') }}, 0) as acceptance_overrun_mins,
        greatest(coalesce(prep_mins, 0) - coalesce(avg_prep_time_mins, 0), 0) as prep_overrun_mins,
        greatest(coalesce(transit_mins, 0) - {{ var('transit_limit_mins') }}, 0) as transit_overrun_mins
    from joined
)

select
    order_id,
    user_id,
    restaurant_id,
    courier_id,
    contract_id,
    shift_id,
    promo_code,
    to_number(to_char(placed_at, 'YYYYMMDD')) as date_key,
    placed_at,
    placed_at::date as order_date,
    hour(placed_at) as order_hour,
    city,
    cuisine_type,
    order_status,
    is_delivered,
    is_cancelled,
    is_peak_hour,

    -- money the customer sees
    subtotal_amount,
    delivery_fee,
    discount_amount,
    total_amount,
    payment_method,
    payment_attempts,
    failed_payment_attempts,
    amount_paid,

    -- money CDEBite keeps. Empty for orders that were not delivered.
    commission_pct,
    case when is_delivered then commission_revenue end as commission_revenue,
    approved_refund_amount,
    pending_refund_amount,
    refund_reason,
    shift_cost_share,
    peak_bonus_cost,
    case
        when is_delivered
            then round(
                commission_revenue + delivery_fee
                - discount_amount - approved_refund_amount - shift_cost_share - peak_bonus_cost, 2
            )
    end as net_contribution_margin,
    shift_id is not null as has_shift_match,
    is_promo_within_rules,

    -- time
    acceptance_mins,
    prep_mins,
    transit_mins,
    total_mins,
    is_late,
    case
        when not is_late then null
        when greatest(acceptance_overrun_mins, prep_overrun_mins, transit_overrun_mins) = 0 then 'No single cause'
        when prep_overrun_mins >= greatest(acceptance_overrun_mins, transit_overrun_mins) then 'Restaurant preparation'
        when transit_overrun_mins >= acceptance_overrun_mins then 'Courier transit'
        else 'Slow acceptance'
    end as main_delay_reason,
    avg_speed_kmh,
    pct_time_standing_still,
    updated_at
from calculated
