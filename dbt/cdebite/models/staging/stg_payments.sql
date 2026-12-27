with cleaned as (
    select
        {{ clean_id('payment_id') }} as payment_id,
        {{ clean_id('order_id') }} as order_id,
        lower({{ clean_text('payment_method') }}) as payment_method,
        lower({{ clean_text('payment_status') }}) as payment_status,
        {{ clean_number('amount') }} as amount,
        upper({{ clean_text('currency') }}) as currency,
        {{ clean_text('provider_txn_ref') }} as provider_txn_ref,
        {{ clean_number('attempt_number', 0) }} as attempt_number,
        {{ clean_timestamp('created_at') }} as created_at,
        {{ clean_timestamp('updated_at') }} as updated_at,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'payments') }}
)

select
    *,
    coalesce(
        payment_status in ('{{ var("successful_payment_statuses") | join("', '") }}'), false
    ) as is_successful
from cleaned
where payment_id is not null
{{ keep_latest('payment_id', 'updated_at') }}
