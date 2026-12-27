with cleaned as (
    select
        {{ clean_id('restaurant_id') }} as restaurant_id,
        {{ clean_text('restaurant_name') }} as restaurant_name,
        initcap({{ clean_text('cuisine_type') }}) as cuisine_type,
        {{ clean_city('city') }} as city,
        {{ clean_text('street_address') }} as street_address,
        {{ clean_number('latitude', 6) }} as latitude,
        {{ clean_number('longitude', 6) }} as longitude,
        {{ clean_number('avg_prep_time_mins') }} as avg_prep_time_mins,
        lower(trim(is_active)) in ('true', 't', '1', 'yes') as is_active,
        {{ clean_timestamp('created_at') }} as created_at,
        {{ clean_timestamp('updated_at') }} as updated_at,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'restaurants') }}
)

select * from cleaned
where restaurant_id is not null
{{ keep_latest('restaurant_id', 'updated_at') }}
