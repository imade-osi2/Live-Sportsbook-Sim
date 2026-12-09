{{ config(materialized='table') }}

with latest_h2h as (
    select *
    from (
        select
            event_id,
            bookmaker_title,
            outcome_name,
            price,
            last_update,
            row_number() over (
                partition by event_id, bookmaker_title, outcome_name
                order by last_update desc
            ) as rn
        from {{ ref('fact_real_odds_history') }}
        where market_key = 'h2h'
    )
    where rn = 1
)

select
    e.event_id,
    e.game_date,
    e.commence_time_et,
    e.home_team,
    e.away_team,
    e.matchup,
    e.game_state,
    e.score_data_status,
    e.odds_data_status,
    e.data_quality_status,
    e.home_score,
    e.away_score,
    e.completed,
    e.score_last_update,
    h.bookmaker_title,
    h.outcome_name,
    h.price as latest_h2h_price,
    h.last_update as odds_last_update
from {{ ref('dim_event_state') }} e
left join latest_h2h h
    on e.event_id = h.event_id
