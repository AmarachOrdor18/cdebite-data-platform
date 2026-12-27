-- Question 4: where do the systems disagree? Only problem orders are listed.
with checked as (
    select
        orders.order_id,
        orders.order_date,
        orders.city,
        orders.is_delivered,
        orders.is_cancelled,
        orders.total_amount,
        orders.subtotal_amount + orders.delivery_fee - orders.discount_amount as calculated_total,
        orders.amount_paid,
        orders.payment_attempts,
        coalesce(payments.successful_charges, 0) as successful_charges
    from {{ ref('fct_orders') }} as orders
    left join {{ ref('int_order_payments') }} as payments on orders.order_id = payments.order_id
)

select
    *,
    amount_paid - total_amount as difference,
    case
        when successful_charges > 1 then 'Charged more than once'
        when is_delivered and successful_charges = 0 then 'Delivered but not paid'
        when is_cancelled and amount_paid > 0 then 'Cancelled but paid'
        when is_delivered and abs(amount_paid - total_amount) > 0.01 then 'Paid amount is wrong'
        else 'Order total does not add up'
    end as issue
from checked
where successful_charges > 1
    or (is_delivered and successful_charges = 0)
    or (is_cancelled and amount_paid > 0)
    or (is_delivered and abs(amount_paid - total_amount) > 0.01)
    or abs(calculated_total - total_amount) > 0.01
