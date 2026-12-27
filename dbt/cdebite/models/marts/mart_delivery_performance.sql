-- Question 2: why are deliveries late or cancelled?
select
    order_date,
    order_hour,
    city,
    cuisine_type,
    is_peak_hour,
    count(*) as orders,
    count_if(is_delivered) as delivered_orders,
    count_if(is_cancelled) as cancelled_orders,
    count_if(is_late) as late_orders,
    count_if(main_delay_reason = 'Restaurant preparation') as late_restaurant_preparation,
    count_if(main_delay_reason = 'Courier transit') as late_courier_transit,
    count_if(main_delay_reason = 'Slow acceptance') as late_slow_acceptance,
    count_if(main_delay_reason = 'No single cause') as late_no_single_cause,
    round(avg(acceptance_mins), 2) as avg_acceptance_mins,
    round(avg(prep_mins), 2) as avg_prep_mins,
    round(avg(transit_mins), 2) as avg_transit_mins,
    round(avg(total_mins), 2) as avg_total_mins
from {{ ref('fct_orders') }}
group by 1, 2, 3, 4, 5
