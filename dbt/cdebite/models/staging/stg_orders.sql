with cleaned as (
    select
        {{ clean_id('order_id') }} as order_id,
        {{ clean_id('user_id') }} as user_id,
        {{ clean_id('restaurant_id') }} as restaurant_id,
        {{ clean_id('courier_id') }} as courier_id,
        upper({{ clean_text('promo_code') }}) as promo_code,
        lower({{ clean_text('order_status') }}) as order_status,
        {{ clean_number('subtotal_amount') }} as subtotal_amount,
        coalesce({{ clean_number('delivery_fee') }}, 0) as delivery_fee,
        coalesce({{ clean_number('discount_amount') }}, 0) as discount_amount,
        {{ clean_number('total_amount') }} as total_amount,
        {{ clean_timestamp('placed_at') }} as placed_at,
        {{ clean_timestamp('preparing_at') }} as preparing_at,
        {{ clean_timestamp('picked_up_at') }} as picked_up_at,
        {{ clean_timestamp('delivered_at') }} as delivered_at,
        {{ clean_timestamp('cancelled_at') }} as cancelled_at,
        {{ clean_timestamp('updated_at') }} as updated_at,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'orders') }}
)

select
    *,
    coalesce(order_status = 'delivered', false)
        or (delivered_at is not null and cancelled_at is null) as is_delivered,
    coalesce(order_status in ('cancelled', 'canceled'), false)
        or cancelled_at is not null as is_cancelled
from cleaned
where order_id is not null
{{ keep_latest('order_id', 'updated_at') }}
