-- One row per order. Retries that repeat the same provider reference count once.
with ranked as (
    select
        *,
        row_number() over (
            partition by order_id, is_successful, coalesce(provider_txn_ref, payment_id)
            order by updated_at desc nulls last
        ) as copy_number
    from {{ ref('stg_payments') }}
    where order_id is not null
)

select
    order_id,
    count(*) as payment_attempts,
    count_if(not is_successful) as failed_attempts,
    count_if(is_successful and copy_number = 1) as successful_charges,
    coalesce(sum(case when is_successful and copy_number = 1 then amount end), 0) as amount_paid,
    max(case when is_successful then payment_method end) as payment_method
from ranked
group by order_id
