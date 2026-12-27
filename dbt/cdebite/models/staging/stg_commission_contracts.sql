with cleaned as (
    select
        upper({{ clean_text('contract_id') }}) as contract_id,
        {{ clean_id('restaurant_id') }} as restaurant_id,
        {{ clean_text('restaurant_name') }} as restaurant_name,
        {{ clean_number('commission_pct') }} as commission_pct,
        coalesce({{ clean_number('onboarding_fee') }}, 0) as onboarding_fee,
        {{ clean_timestamp('effective_from') }}::date as effective_from,
        coalesce({{ clean_timestamp('effective_to') }}::date, '2099-12-31'::date) as effective_to,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'commission_contracts') }}
)

select * from cleaned
where contract_id is not null
{{ keep_latest('contract_id') }}
