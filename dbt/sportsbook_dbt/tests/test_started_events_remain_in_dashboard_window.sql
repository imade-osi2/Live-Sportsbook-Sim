with expected as (
    select distinct s.event_id
    from {{ ref('dim_event_state') }} s
    inner join {{ ref('agg_latest_real_odds_by_game') }} o
        on s.event_id = o.event_id
    where {{ dashboard_event_window('s') }}
),

actual as (
    select distinct event_id
    from {{ ref('agg_best_price_by_outcome') }}

    union distinct

    select distinct event_id
    from {{ ref('agg_live_market_board') }}
    where game_state in ('live', 'stale', 'final')
      and game_date = current_date("America/New_York")
)

select e.event_id
from expected e
left join actual a
    on e.event_id = a.event_id
where a.event_id is null
