{{ config(materialized='table') }}

with eligible_events as (
    select
        event_id,
        game_state,
        game_date,
        commence_time,
        score_last_update
    from {{ ref('dim_event_state') }} s
    where {{ dashboard_event_window('s') }}
),

current_market as (
    select o.*
    from {{ ref('agg_latest_real_odds_by_game') }} o
    inner join eligible_events e
        on o.event_id = e.event_id
),

suggestion_stats as (
    select
        count(*) as total_suggestions,
        avg(heuristic_expected_value) as avg_heuristic_expected_value,
        avg(heuristic_edge) as avg_heuristic_edge,
        sum(case when confidence_tier = 'high' then 1 else 0 end) as high_confidence_suggestions,
        max(last_update) as suggestions_last_update
    from {{ ref('agg_suggested_bets_board') }} s
    inner join eligible_events e
        on s.event_id = e.event_id
),

evaluation_stats as (
    select
        sum(case when bet_result = 'win' then 1 else 0 end) as total_wins,
        sum(case when bet_result = 'loss' then 1 else 0 end) as total_losses,
        sum(case when clv_result = 'beat_close' then 1 else 0 end) as beat_close_count,
        countif(clv_result is not null) as evaluated_clv_suggestions,
        safe_divide(
            sum(case when clv_result = 'beat_close' then 1 else 0 end),
            countif(clv_result is not null)
        ) as beat_close_rate
    from {{ ref('fact_bet_evaluation') }}
),

market_stats as (
    select
        count(distinct event_id) as active_games
    from current_market
),

bookmaker_stats as (
    select
        count(distinct bookmaker_title) as bookmakers_tracked
    from {{ ref('agg_latest_real_odds_by_game') }} o
    where {{ dashboard_source_window('o') }}
),

freshness as (
    select
        max(last_update) as odds_last_update
    from {{ ref('agg_latest_real_odds_by_game') }} o
    where {{ dashboard_source_window('o') }}
),

score_freshness as (
    select
        max(e.score_last_update) as score_last_update
    from eligible_events e
)

select
    m.active_games,
    b.bookmakers_tracked,
    s.total_suggestions,
    s.high_confidence_suggestions,
    round(s.avg_heuristic_expected_value, 4) as avg_heuristic_expected_value,
    round(s.avg_heuristic_edge, 4) as avg_heuristic_edge,
    -- Legacy aliases remain available while scorecards are relabeled in Looker.
    round(s.avg_heuristic_expected_value, 4) as avg_expected_value,
    round(s.avg_heuristic_edge, 4) as avg_edge,
    'Heuristic expected value, not a predictive model' as expected_value_metric_label,
    e.total_wins,
    e.total_losses,
    e.beat_close_count,
    e.evaluated_clv_suggestions,
    round(e.beat_close_rate, 4) as beat_close_rate,
    round(e.beat_close_rate * 100, 2) as beat_close_pct,
    f.odds_last_update,
    sf.score_last_update,
    s.suggestions_last_update
from market_stats m
cross join bookmaker_stats b
cross join suggestion_stats s
cross join evaluation_stats e
cross join freshness f
cross join score_freshness sf
