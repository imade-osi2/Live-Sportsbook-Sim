{{ config(
    materialized='table',
    partition_by={"field": "game_date", "data_type": "date"},
    cluster_by=["event_id", "current_game_state", "bookmaker_title"]
) }}

with active_events as (
    select
        event_id,
        game_state as current_game_state,
        game_date,
        commence_time,
        score_last_update,
        odds_last_update
    from {{ ref('dim_event_state') }} s
    where {{ dashboard_event_window('s', false) }}
)

select
    e.suggestion_id,
    e.event_id,
    e.commence_time,
    e.game_date,
    e.commence_time_et,
    e.matchup,
    a.current_game_state,
    e.bookmaker_title,
    e.market_key,
    e.outcome_name,
    e.suggested_price,
    e.suggested_point,
    e.entry_last_update,
    e.heuristic_edge,
    e.heuristic_expected_value,
    e.confidence_tier,
    e.closing_price_proxy,
    e.closing_point_proxy,
    e.closing_last_update,
    e.clv_result,
    e.clv_evaluation_status,
    e.bet_result,
    e.bet_evaluation_status,
    a.score_last_update,
    a.odds_last_update,
    case
        when a.score_last_update is null then a.odds_last_update
        when a.odds_last_update is null then a.score_last_update
        else greatest(a.score_last_update, a.odds_last_update)
    end as data_freshness_timestamp
from {{ ref('fact_bet_evaluation') }} e
inner join active_events a
    on e.event_id = a.event_id
