{{ config(materialized='table') }}

with priced_events as (
    select distinct event_id
    from {{ ref('agg_latest_real_odds_by_game') }}
),

eligible_event_states as (
    select
        s.event_id,
        s.game_state,
        s.odds_last_update
    from {{ ref('dim_event_state') }} s
    inner join priced_events p
        on s.event_id = p.event_id
    where {{ dashboard_event_window('s') }}
)

select
    game_state,
    count(*) as game_count,
    max(odds_last_update) as latest_odds_update
from eligible_event_states
group by 1
order by game_count desc
