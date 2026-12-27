-- No name, phone or plain email here. Analysts get a hash, which still counts and joins.
with order_history as (
    select
        user_id,
        min(placed_at) as first_order_at,
        max(placed_at) as last_order_at,
        count_if(is_delivered) as delivered_orders
    from {{ ref('stg_orders') }}
    group by user_id
)

select
    users.user_id,
    sha2(users.email) as email_hash,
    users.has_valid_email,
    users.city,
    users.account_status,
    users.signup_at,
    order_history.first_order_at,
    order_history.last_order_at,
    coalesce(order_history.delivered_orders, 0) as delivered_orders,
    case
        when coalesce(order_history.delivered_orders, 0) = 0 then 'No orders'
        when order_history.delivered_orders = 1 then 'One-time'
        when order_history.delivered_orders < 5 then 'Repeat'
        else 'Loyal'
    end as customer_segment
from {{ ref('stg_users') }} as users
left join order_history on users.user_id = order_history.user_id
