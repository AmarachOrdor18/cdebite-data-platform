with cleaned as (
    select
        upper({{ clean_text('campaign_promo_id') }}) as campaign_promo_id,
        {{ clean_text('campaign_name') }} as campaign_name,
        upper({{ clean_text('promo_code') }}) as promo_code,  -- 'save20' becomes 'SAVE20'
        lower({{ clean_text('discount_type') }}) as discount_type,
        {{ clean_number('discount_value') }} as discount_value,
        coalesce({{ clean_number('min_order_subtotal') }}, 0) as min_order_subtotal,
        {{ clean_timestamp('start_date') }}::date as start_date,
        {{ clean_timestamp('end_date') }}::date as end_date,
        case
            when upper(trim(target_city)) = 'ALL' then 'All'
            else {{ clean_city('target_city') }}
        end as target_city,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'marketing_promos') }}
)

select * from cleaned
where promo_code is not null
{{ keep_latest('promo_code', 'start_date') }}
