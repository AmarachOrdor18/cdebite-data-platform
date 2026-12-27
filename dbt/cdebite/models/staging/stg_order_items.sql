with cleaned as (
    select
        {{ clean_id('order_item_id') }} as order_item_id,
        {{ clean_id('order_id') }} as order_id,
        {{ clean_text('item_name') }} as item_name,
        initcap({{ clean_text('item_category') }}) as item_category,
        {{ clean_number('quantity', 0) }} as quantity,
        {{ clean_number('unit_price') }} as unit_price,
        {{ clean_number('line_total') }} as line_total,
        {{ clean_timestamp('created_at') }} as created_at,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'order_items') }}
)

select * from cleaned
where order_item_id is not null
{{ keep_latest('order_item_id') }}
