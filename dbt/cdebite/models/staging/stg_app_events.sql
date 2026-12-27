{{ config(materialized='incremental', unique_key='event_id', on_schema_change='append_new_columns') }}

-- Incremental on load time, not on event time. An event that arrives days late still gets in.
with cleaned as (
    select
        {{ clean_id('event_id') }} as event_id,
        {{ clean_text('session_id') }} as session_id,
        {{ clean_id('user_id') }} as user_id,
        {{ clean_id('order_id') }} as order_id,
        {{ clean_id('restaurant_id') }} as restaurant_id,
        lower({{ clean_text('event_name') }}) as event_name,
        {{ clean_timestamp('event_timestamp') }} as event_timestamp,
        {{ clean_timestamp('ingested_at') }} as source_ingested_at,
        upper({{ clean_text('promo_code') }}) as promo_code,
        lower({{ clean_text('device_platform') }}) as device_platform,
        {{ clean_text('app_version') }} as app_version,
        {{ clean_city('city') }} as city,
        try_parse_json(event_properties) as event_properties,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'app_events') }}
)

select * from cleaned
where event_id is not null
{% if is_incremental() %}
    and _ingested_at > (select coalesce(max(_ingested_at), '1900-01-01'::timestamp_ntz) from {{ this }})
{% endif %}
{{ keep_latest('event_id') }}
