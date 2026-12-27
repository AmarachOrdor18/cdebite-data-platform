{{ config(materialized='incremental', unique_key='ping_key', on_schema_change='append_new_columns') }}

-- A phone that retries can send one position twice with two ping IDs.
-- So the key is courier + time, and not ping_id.
with cleaned as (
    select
        {{ clean_id('ping_id') }} as ping_id,
        {{ clean_id('courier_id') }} as courier_id,
        {{ clean_id('order_id') }} as order_id,
        {{ clean_timestamp('ping_timestamp') }} as ping_timestamp,
        {{ clean_timestamp('received_at') }} as received_at,
        {{ clean_number('latitude', 6) }} as latitude,
        {{ clean_number('longitude', 6) }} as longitude,
        {{ clean_number('speed_kmh') }} as speed_kmh,
        {{ clean_number('heading_deg') }} as heading_deg,
        {{ clean_number('accuracy_m') }} as accuracy_m,
        lower({{ clean_text('courier_status') }}) as courier_status,
        {{ clean_number('battery_pct') }} as battery_pct,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'driver_gps_pings') }}
)

select
    md5(courier_id || '|' || ping_timestamp::varchar) as ping_key,
    *,
    -- a box around mainland Portugal: anything outside is a GPS error
    coalesce(latitude between 36.8 and 42.3 and longitude between -9.6 and -6.1, false)
        as is_valid_location
from cleaned
where courier_id is not null
    and ping_timestamp is not null
{% if is_incremental() %}
    and _ingested_at > (select coalesce(max(_ingested_at), '1900-01-01'::timestamp_ntz) from {{ this }})
{% endif %}
{{ keep_latest('courier_id, ping_timestamp') }}
