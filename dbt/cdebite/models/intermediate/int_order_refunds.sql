-- One row per order. Only approved refunds are a real cost. Pending ones are kept apart.
select
    order_id,
    count(*) as refund_tickets,
    coalesce(sum(case when refund_status = 'approved' then refund_amount end), 0) as approved_refund_amount,
    coalesce(sum(case when refund_status = 'pending' then refund_amount end), 0) as pending_refund_amount,
    min(reason) as refund_reason
from {{ ref('stg_support_refunds') }}
where order_id is not null
group by order_id
