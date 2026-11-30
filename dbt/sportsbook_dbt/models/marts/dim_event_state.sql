{{ config(
    materialized='table',
    partition_by={"field": "game_date", "data_type": "date"},
    cluster_by=["event_id", "game_state"]
) }}

with latest_scores as (
    select *
    from (
        select
            event_id,
            completed,
            home_score,
            away_score,
            last_update,
            row_number() over (
                partition by event_id
                order by last_update desc nulls last, score_record_id desc
            ) as rn
        from {{ ref('fact_real_scores') }}
    )
    where rn = 1
),

latest_odds as (
    select
        event_id,
        max(last_update) as odds_last_update
    from {{ ref('fact_real_odds_history') }}
    group by 1
)

select
    e.event_id,
    e.game_date,
    e.commence_time,
    e.commence_time_et,
    e.home_team,
    e.away_team,
    e.matchup,
    case
        when s.completed is true then 'final'
        when e.commence_time > current_timestamp() then 'pregame'
        when (s.home_score is not null or s.away_score is not null)
             and s.last_update >= timestamp_sub(current_timestamp(), interval 6 hour)
            then 'live'
        else 'historical'
    end as game_state,
    s.home_score,
    s.away_score,
    s.completed,
    s.last_update as score_last_update,
    o.odds_last_update
from {{ ref('dim_events') }} e
left join latest_scores s
    on e.event_id = s.event_id
left join latest_odds o
    on e.event_id = o.event_id
