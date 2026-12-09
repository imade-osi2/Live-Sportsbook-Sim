with expected as (
    select
        s.game_state,
        count(*) as game_count
    from {{ ref('dim_event_state') }} s
    inner join (
        select distinct event_id
        from {{ ref('agg_latest_real_odds_by_game') }}
    ) o
        on s.event_id = o.event_id
    where {{ dashboard_event_window('s') }}
    group by 1
),

actual as (
    select
        game_state,
        game_count
    from {{ ref('agg_live_vs_pregame_market_mix') }}
)

select
    coalesce(e.game_state, a.game_state) as game_state,
    e.game_count as expected_game_count,
    a.game_count as actual_game_count
from expected e
full outer join actual a
    on e.game_state = a.game_state
where coalesce(e.game_count, 0) != coalesce(a.game_count, 0)
