{{ config(
    materialized='table',
    partition_by={"field": "game_date", "data_type": "date"},
    cluster_by=["event_id", "market_key", "outcome_name"]
) }}

with game_states as (
    select
        event_id,
        commence_time,
        game_date,
        game_state,
        score_last_update,
        odds_last_update
    from {{ ref('dim_event_state') }}
),

latest_prices as (
    select
        o.event_id,
        o.commence_time,
        o.game_date,
        o.commence_time_et,
        o.matchup,
        g.game_state,
        case
            when o.game_date = current_date("America/New_York") then 'today'
            when o.game_date = date_add(current_date("America/New_York"), interval 1 day) then 'tomorrow'
            else 'upcoming'
        end as slate_bucket,
        market_key,
        outcome_name,
        bookmaker_title,
        price,
        point,
        last_update,
        case
            when price < 0 then abs(price) / (abs(price) + 100.0)
            else 100.0 / (price + 100.0)
        end as implied_prob
    from {{ ref('agg_latest_real_odds_by_game') }} o
    inner join game_states g
        on o.event_id = g.event_id
    where {{ dashboard_event_window('g') }}
),

ranked as (
    select
        *,
        row_number() over (
            partition by event_id, market_key, outcome_name, cast(point as string)
            order by price desc, last_update desc, bookmaker_title
        ) as best_rank,
        row_number() over (
            partition by event_id, market_key, outcome_name, cast(point as string)
            order by price asc, last_update desc, bookmaker_title
        ) as worst_rank
    from latest_prices
),

best_prices as (
    select
        event_id,
        commence_time,
        game_date,
        commence_time_et,
        matchup,
        game_state,
        slate_bucket,
        market_key,
        outcome_name,
        bookmaker_title as best_bookmaker,
        price as best_price,
        point as best_point,
        implied_prob as best_implied_prob,
        last_update as best_price_last_update
    from ranked
    where best_rank = 1
),

worst_prices as (
    select
        event_id,
        market_key,
        outcome_name,
        point as worst_point,
        bookmaker_title as worst_bookmaker,
        price as worst_price,
        implied_prob as worst_implied_prob,
        last_update as worst_price_last_update
    from ranked
    where worst_rank = 1
)

select
    b.event_id,
    b.commence_time,
    b.game_date,
    b.commence_time_et,
    b.matchup,
    b.game_state,
    b.slate_bucket,
    b.market_key,
    b.outcome_name,
    b.best_bookmaker,
    b.best_price,
    b.best_point,
    w.worst_bookmaker,
    w.worst_price,
    w.worst_point,
    b.best_price - w.worst_price as price_gap,
    round(abs(b.best_implied_prob - w.worst_implied_prob) * 100, 2) as implied_prob_gap_pp,
    b.best_price_last_update,
    w.worst_price_last_update,
    case
        when b.best_price_last_update is null then w.worst_price_last_update
        when w.worst_price_last_update is null then b.best_price_last_update
        else greatest(b.best_price_last_update, w.worst_price_last_update)
    end as data_freshness_timestamp,
    g.score_last_update
from best_prices b
left join worst_prices w
    on b.event_id = w.event_id
   and b.market_key = w.market_key
   and b.outcome_name = w.outcome_name
   and (
        b.best_point = w.worst_point
        or (b.best_point is null and w.worst_point is null)
   )
left join game_states g
    on b.event_id = g.event_id
