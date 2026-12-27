with cleaned as (
    select
        {{ clean_id('courier_id') }} as courier_id,
        initcap({{ clean_text('full_name') }}) as full_name,
        nullif(regexp_replace(phone_number, '[^0-9+]', ''), '') as phone_number,
        {{ clean_city('city') }} as city,
        lower({{ clean_text('vehicle_type') }}) as vehicle_type,
        {{ clean_timestamp('created_at') }} as created_at,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'couriers') }}
)

select * from cleaned
where courier_id is not null
{{ keep_latest('courier_id') }}
