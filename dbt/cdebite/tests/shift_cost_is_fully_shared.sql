-- The shares given to orders must add back up to the cost of the shift
select shift_id, sum(shift_cost_share) as shared, max(shift_base_cost) as shift_cost
from {{ ref('int_order_courier_cost') }}
inner join {{ ref('stg_courier_shifts') }} using (shift_id)
group by shift_id
having abs(sum(shift_cost_share) - max(shift_base_cost)) > 0.05