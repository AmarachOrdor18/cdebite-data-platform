-- Two contracts valid on the same day would double an order in fct_orders
select a.contract_id, b.contract_id as overlaps_with
from {{ ref('stg_commission_contracts') }} as a
inner join {{ ref('stg_commission_contracts') }} as b
    on a.restaurant_id = b.restaurant_id
    and a.contract_id < b.contract_id
    and a.effective_from <= b.effective_to
    and b.effective_from <= a.effective_to
