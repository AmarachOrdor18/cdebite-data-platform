{# Use the schema name exactly as written (MARTS), not STAGING_MARTS #}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {{ (custom_schema_name or target.schema) | trim }}
{%- endmacro %}


{# Trim, and turn empty text into null #}
{% macro clean_text(column) -%}
    nullif(trim({{ column }}), '')
{%- endmacro %}


{# '#C2C37A5D-...' and 'c2c37a5d-...' become the same ID #}
{% macro clean_id(column) -%}
    nullif(lower(replace(trim({{ column }}), '#', '')), '')
{%- endmacro %}


{# '€1,234.50' -> 1234.50. Bad values become null and never crash the run #}
{% macro clean_number(column, scale=2) -%}
    try_to_decimal(regexp_replace({{ column }}, '[^0-9.-]', ''), 18, {{ scale }})
{%- endmacro %}


{# lisboa, LISBON and ' Lisbon ' -> Lisbon #}
{% macro clean_city(column) -%}
    case lower(trim({{ column }}))
        when 'lisboa' then 'Lisbon'
        when 'oporto' then 'Porto'
        else initcap({{ clean_text(column) }})
    end
{%- endmacro %}


{# Read every date style we expect and return UTC. Slash dates are day first, as in Portugal #}
{% macro clean_timestamp(column) -%}
    case
        when {{ column }} is null then null
        when regexp_like(trim({{ column }}), '[0-9]{13}')
            then to_timestamp_ntz(try_to_number(trim({{ column }})), 3)
        when regexp_like(trim({{ column }}), '[0-9]{10}')
            then to_timestamp_ntz(try_to_number(trim({{ column }})), 0)
        when regexp_like(trim({{ column }}), '[0-9]{1,2}[/-][0-9]{1,2}[/-][0-9]{4}.*')
            then coalesce(
                try_to_timestamp_ntz(replace(trim({{ column }}), '-', '/'), 'DD/MM/YYYY HH24:MI:SS'),
                try_to_timestamp_ntz(replace(trim({{ column }}), '-', '/'), 'DD/MM/YYYY HH24:MI'),
                try_to_timestamp_ntz(replace(trim({{ column }}), '-', '/'), 'DD/MM/YYYY')
            )
        when regexp_like(trim({{ column }}), '.*[0-9]:[0-9]{2}.*(Z|[+-][0-9]{2}:?[0-9]{2})')
            then convert_timezone('UTC', try_to_timestamp_tz(trim({{ column }})))::timestamp_ntz
        else try_to_timestamp_ntz(
            {# '2026-10-02 4:36' -> '2026-10-02 04:36' #}
            regexp_replace(trim({{ column }}), '^(.{10})[ T]([0-9]):', '\\1 0\\2:')
        )
    end
{%- endmacro %}


{# Keep one row per key: the most recently changed, then the most recently loaded #}
{% macro keep_latest(key, changed_at=none) -%}
    qualify row_number() over (
        partition by {{ key }}
        order by {% if changed_at %}{{ changed_at }} desc nulls last, {% endif %}_ingested_at desc
    ) = 1
{%- endmacro %}


{% macro is_peak(ts) -%}
    coalesce(hour({{ ts }}) in ({{ var('peak_hours') | join(', ') }}), false)
{%- endmacro %}


{# Minutes between two times. A negative gap is a data error, so it becomes null #}
{% macro minutes_between(start_ts, end_ts) -%}
    case when {{ end_ts }} >= {{ start_ts }}
        then round(datediff('second', {{ start_ts }}, {{ end_ts }}) / 60.0, 2)
    end
{%- endmacro %}
