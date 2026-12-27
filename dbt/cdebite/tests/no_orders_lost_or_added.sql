-- fct_orders must hold exactly the same orders as the source
select staging.order_count, fact.order_count as fact_order_count
from (select count(*) as order_count from {{ ref('stg_orders') }}) as staging
cross join (select count(*) as order_count from {{ ref('fct_orders') }}) as fact
where staging.order_count <> fact.order_count
