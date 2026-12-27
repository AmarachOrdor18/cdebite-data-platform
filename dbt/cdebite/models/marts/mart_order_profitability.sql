-- Question 1: which orders make money?
select
    order_date,
    city,
    cuisine_type,
    is_peak_hour,
    promo_code is not null as used_promo,
    count(*) as delivered_orders,
    sum(subtotal_amount) as food_sales,
    sum(commission_revenue) as commission_revenue,
    sum(delivery_fee) as delivery_fees,
    sum(discount_amount) as discounts,
    sum(approved_refund_amount) as refunds,
    sum(shift_cost_share + peak_bonus_cost) as courier_cost,
    sum(net_contribution_margin) as net_contribution_margin,
    round(avg(net_contribution_margin), 2) as avg_margin_per_order,
    count_if(net_contribution_margin < 0) as loss_making_orders,
    count_if(not has_shift_match) as orders_without_courier_cost
from {{ ref('fct_orders') }}
where is_delivered
group by 1, 2, 3, 4, 5
