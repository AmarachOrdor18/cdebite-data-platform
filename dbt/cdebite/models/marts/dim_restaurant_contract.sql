-- One row per contract period (type 2 history). Orders use the rate valid on their own date.
select
    contract_id,
    restaurant_id,
    commission_pct,
    onboarding_fee,
    effective_from,
    effective_to,
    current_date() between effective_from and effective_to as is_current,
    commission_pct - lag(commission_pct) over (
        partition by restaurant_id order by effective_from
    ) as change_from_previous_pct
from {{ ref('stg_commission_contracts') }}
