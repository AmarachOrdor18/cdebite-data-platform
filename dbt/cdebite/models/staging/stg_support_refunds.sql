with cleaned as (
    select
        upper({{ clean_text('ticket_id') }}) as ticket_id,
        {{ clean_id('order_id') }} as order_id,  -- some IDs look like '#C2C37A5D-...'
        lower({{ clean_text('reason') }}) as reason,
        {{ clean_number('refund_amount') }} as refund_amount,
        lower({{ clean_text('status') }}) as refund_status,
        {{ clean_timestamp('created_at') }} as created_at,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'support_refunds') }}
)

select * from cleaned
where ticket_id is not null
{{ keep_latest('ticket_id') }}
