{{ config(severity='warn') }}
-- A refund with no order means an ID is wrong in the support sheet
select refunds.ticket_id, refunds.order_id
from {{ ref('stg_support_refunds') }} as refunds
left join {{ ref('stg_orders') }} as orders on refunds.order_id = orders.order_id
where orders.order_id is null
