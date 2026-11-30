{{ config(
    materialized='incremental',
    partition_by={"field": "game_date", "data_type": "date"},
    cluster_by=["event_id", "bookmaker_title", "market_key", "confidence_tier"],
    unique_key='suggestion_id',
    incremental_strategy='merge',
    on_schema_change='append_new_columns'
) }}

with market_prices as (
    select
        o.event_id,
        state.commence_time,
        o.game_date,
        o.commence_time_et,
        o.matchup,
        state.game_state,
        o.bookmaker_title,
        o.market_key,
        o.outcome_name,
        o.price,
        o.point,
        o.last_update
    from {{ ref('agg_latest_real_odds_by_game') }} o
    inner join {{ ref('dim_event_state') }} state
        using (event_id)
),

priced as (
    select
        event_id,
        commence_time,
        game_date,
        commence_time_et,
        matchup,
        game_state,
        bookmaker_title,
        market_key,
        outcome_name,
        price,
        point,
        last_update,

        case
            when price < 0 then abs(price) / (abs(price) + 100.0)
            else 100.0 / (price + 100.0)
        end as implied_probability
    from market_prices
),

modeled as (
    select
        *,
        case
            when market_key = 'h2h' and price >= 200 then implied_probability + 0.035
            when market_key = 'h2h' and price between 120 and 199 then implied_probability + 0.025
            when market_key = 'spreads' then implied_probability + 0.015
            when market_key = 'totals' then implied_probability + 0.010
            else implied_probability + 0.005
        end as heuristic_estimated_fair_probability
    from priced
),

scored as (
    select
        *,
        heuristic_estimated_fair_probability - implied_probability as heuristic_edge,
        (heuristic_estimated_fair_probability *
            case
                when price > 0 then price / 100.0
                else 100.0 / abs(price)
            end
        ) - (1 - heuristic_estimated_fair_probability) as heuristic_expected_value
    from modeled
)

select
    to_hex(md5(concat(
        cast(event_id as string), '|',
        bookmaker_title, '|',
        market_key, '|',
        outcome_name, '|',
        coalesce(cast(point as string), 'no_point'), '|',
        cast(last_update as string)
    ))) as suggestion_id,
    event_id,
    commence_time,
    game_date,
    commence_time_et,
    matchup,
    game_state,
    bookmaker_title,
    market_key,
    outcome_name,
    price,
    point,
    last_update,
    implied_probability,
    heuristic_estimated_fair_probability,
    heuristic_edge,
    heuristic_expected_value,
    -- Retained aliases keep existing dashboard fields available during the Looker update.
    heuristic_estimated_fair_probability as estimated_fair_probability,
    heuristic_edge as edge,
    heuristic_expected_value as expected_value,
    'Heuristic price-adjustment estimate; not a predictive model or betting recommendation'
        as methodology_label,
    case
        when heuristic_edge >= 0.03 and heuristic_expected_value > 0.05 then 'high'
        when heuristic_edge >= 0.015 and heuristic_expected_value > 0.01 then 'medium'
        else 'low'
    end as confidence_tier,
    case
        when market_key = 'h2h' and heuristic_edge >= 0.03 then 'Heuristic plus-money price signal versus implied market probability'
        when market_key = 'spreads' and heuristic_edge >= 0.015 then 'Heuristic spread price signal versus implied probability'
        when market_key = 'totals' and heuristic_edge >= 0.01 then 'Heuristic totals price signal versus implied probability'
        else 'Monitor only, weak edge'
    end as rationale
from scored
where heuristic_expected_value > 0
  and commence_time >= current_timestamp()
  and commence_time < timestamp_add(current_timestamp(), interval 7 day)
  and game_state in ('pregame', 'live')
