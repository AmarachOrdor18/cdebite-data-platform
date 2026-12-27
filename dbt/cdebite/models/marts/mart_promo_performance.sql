-- Question 3: which promo codes bring people back, and which are used once?
with delivered as (
    select
        *,
        row_number() over (partition by user_id order by placed_at, order_id) as order_number,
        lead(placed_at) over (partition by user_id order by placed_at, order_id) as next_order_at
    from {{ ref('fct_orders') }}
    where is_delivered
),

per_user as (
    select
        promo_code,
        user_id,
        count(*) as orders,
        sum(discount_amount) as discount_given,
        sum(net_contribution_margin) as net_contribution_margin,
        count_if(not is_promo_within_rules) as orders_outside_rules,
        max(iff(order_number = 1, 1, 0)) as is_new_customer,
        max(iff(next_order_at is not null, 1, 0)) as ordered_again,
        max(iff(datediff('day', placed_at, next_order_at) <= 30, 1, 0)) as ordered_again_30d
    from delivered
    where promo_code is not null
    group by 1, 2
)

select
    per_user.promo_code,
    promos.campaign_name,
    promos.discount_type,
    promos.target_city,
    count(*) as customers,
    sum(per_user.orders) as orders,
    sum(per_user.is_new_customer) as new_customers,
    sum(per_user.ordered_again) as customers_who_ordered_again,
    count(*) - sum(per_user.ordered_again) as one_time_customers,
    round(100.0 * sum(per_user.ordered_again) / count(*), 2) as repeat_rate_pct,
    round(100.0 * sum(per_user.ordered_again_30d) / count(*), 2) as repeat_rate_30d_pct,
    sum(per_user.discount_given) as discount_given,
    sum(per_user.net_contribution_margin) as net_contribution_margin,
    sum(per_user.orders_outside_rules) as orders_outside_campaign_rules
from per_user
left join {{ ref('dim_promo') }} as promos on per_user.promo_code = promos.promo_code
group by 1, 2, 3, 4
