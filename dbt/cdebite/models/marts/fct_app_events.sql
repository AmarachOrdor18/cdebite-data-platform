{{ config(materialized='incremental', unique_key='event_id', cluster_by=['event_date']) }}

select
    events.event_id,
    events.session_id,
    events.user_id,
    events.order_id,
    events.restaurant_id,
    events.event_name,
    steps.step_number as funnel_step,
    steps.step_name as funnel_step_name,
    events.event_timestamp,
    events.event_timestamp::date as event_date,
    events.promo_code,
    events.device_platform,
    events.app_version,
    events.city,
    events.event_properties,
    events._ingested_at
from {{ ref('stg_app_events') }} as events
left join {{ ref('funnel_event_map') }} as steps on events.event_name = steps.event_name
{% if is_incremental() %}
where events._ingested_at > (select coalesce(max(_ingested_at), '1900-01-01'::timestamp_ntz) from {{ this }})
{% endif %}
