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
),

state_inputs as (
    select
        e.*,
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
),

freshness_flags as (
    select
        *,
        case
            when home_score is null and away_score is null then 'missing'
            when home_score is null or away_score is null then 'incomplete'
            when score_last_update is null then 'missing'
            when score_last_update >= timestamp_sub(current_timestamp(), interval 30 minute)
                then 'fresh'
            else 'stale'
        end as score_data_status,
        case
            when odds_last_update is null then 'missing'
            when odds_last_update >= timestamp_sub(current_timestamp(), interval 30 minute)
                then 'fresh'
            else 'stale'
        end as odds_data_status
    from state_inputs
)

select
    event_id,
    game_date,
    commence_time,
    commence_time_et,
    home_team,
    away_team,
    matchup,
    case
        when completed is true then 'final'
        when commence_time > current_timestamp() then 'pregame'
        when game_date = current_date("America/New_York")
             and score_data_status = 'fresh' then 'live'
        when game_date = current_date("America/New_York") then 'stale'
        else 'historical'
    end as game_state,
    home_score,
    away_score,
    completed,
    score_last_update,
    odds_last_update,
    score_data_status,
    odds_data_status,
    case
        when score_data_status in ('missing', 'incomplete')
             and odds_data_status = 'missing' then 'missing_score_and_odds'
        when score_data_status in ('missing', 'incomplete') then 'missing_or_incomplete_score'
        when odds_data_status = 'missing' then 'missing_odds'
        when score_data_status = 'stale' and odds_data_status = 'stale' then 'stale_score_and_odds'
        when score_data_status = 'stale' then 'stale_score'
        when odds_data_status = 'stale' then 'stale_odds'
        else 'fresh'
    end as data_quality_status
from freshness_flags
