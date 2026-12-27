select
    items.order_item_id,
    items.order_id,
    orders.restaurant_id,
    to_number(to_char(orders.placed_at, 'YYYYMMDD')) as date_key,
    items.item_name,
    items.item_category,
    items.quantity,
    items.unit_price,
    items.line_total
from {{ ref('stg_order_items') }} as items
inner join {{ ref('stg_orders') }} as orders on items.order_id = orders.order_id
