with cleaned as (
    select
        {{ clean_id('user_id') }} as user_id,
        initcap({{ clean_text('full_name') }}) as full_name,
        nullif(lower(regexp_replace(email, '[[:space:]]', '')), '') as email_cleaned,
        nullif(regexp_replace(phone_number, '[^0-9+]', ''), '') as phone_number,
        {{ clean_city('city') }} as city,
        {{ clean_timestamp('signup_at') }} as signup_at,
        lower({{ clean_text('account_status') }}) as account_status,
        {{ clean_timestamp('updated_at') }} as updated_at,
        {{ clean_timestamp('_ingested_at') }} as _ingested_at
    from {{ source('raw', 'users') }}
)

select
    user_id,
    full_name,
    case
        when regexp_like(email_cleaned, '[a-z0-9._%+-]+@[a-z0-9.-]+[.][a-z]{2,}') then email_cleaned
    end as email,
    email is not null as has_valid_email,
    phone_number,
    city,
    signup_at,
    account_status,
    updated_at,
    _ingested_at
from cleaned
where user_id is not null
{{ keep_latest('user_id', 'updated_at') }}
