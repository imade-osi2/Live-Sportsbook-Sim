{{ config(materialized='table') }}

with priced_events as (
    select distinct event_id
    from {{ ref('agg_latest_real_odds_by_game') }}
    where commence_time >= current_timestamp()
      and commence_time < timestamp_add(current_timestamp(), interval 7 day)
)

select
    s.game_state,
    count(*) as game_count,
    max(s.odds_last_update) as latest_odds_update
from {{ ref('dim_event_state') }} s
inner join priced_events p
    on s.event_id = p.event_id
where s.game_state in ('pregame', 'live', 'final')
group by 1
order by game_count desc
