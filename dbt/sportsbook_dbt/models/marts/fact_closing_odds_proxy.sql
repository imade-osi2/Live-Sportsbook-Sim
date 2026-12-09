{{ config(
    materialized='table',
    partition_by={"field": "game_date", "data_type": "date"},
    cluster_by=["event_id", "bookmaker_title", "market_key", "outcome_name"]
) }}

with pre_tipoff_prices as (
    select
        o.event_id,
        e.game_date,
        e.commence_time,
        o.bookmaker_title,
        o.market_key,
        o.outcome_name,
        o.price,
        o.point,
        o.last_update,
        row_number() over (
            partition by o.event_id, o.bookmaker_title, o.market_key, o.outcome_name, cast(o.point as string)
            order by o.last_update desc
        ) as rn
    from {{ ref('fact_real_odds_history') }} o
    inner join {{ ref('dim_events') }} e
        on o.event_id = e.event_id
    where o.last_update <= e.commence_time
)

select
    event_id,
    game_date,
    commence_time,
    bookmaker_title,
    market_key,
    outcome_name,
    price as closing_price_proxy,
    point as closing_point_proxy,
    last_update as closing_last_update
from pre_tipoff_prices
where rn = 1
