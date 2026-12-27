with cleaned as (
    select
        upper({{ clean_text('shift_id') }}) as shift_id,
        {{ clean_id('courier_id') }} as courier_id,
        {{ clean_city('city') }} as city,
        lower({{ clean_text('vehicle_type') }}) as vehicle_type,
        {{ clean_timestamp('shift_start_ts') }} as shift_start_at,
        {{ clean_timestamp('shift_end_ts') }} as shift_end_at,
        {{ clean_number('base_hourly_rate') }} as base_hourly_rate,
        coalesce({{ clean_number('peak_bonus_per_order') }}, 0) as peak_bonus_per_order,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'courier_shifts') }}
)

select
    *,
    round(datediff('minute', shift_start_at, shift_end_at) / 60.0, 2) as shift_hours,
    round(datediff('minute', shift_start_at, shift_end_at) / 60.0 * base_hourly_rate, 2)
        as shift_base_cost
from cleaned
where shift_id is not null
{{ keep_latest('shift_id') }}
