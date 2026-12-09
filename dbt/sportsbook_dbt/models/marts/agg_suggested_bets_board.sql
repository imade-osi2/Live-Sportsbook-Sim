{{ config(
    materialized='table',
    partition_by={"field": "game_date", "data_type": "date"},
    cluster_by=["event_id", "bookmaker_title", "market_key", "confidence_tier"]
) }}

with latest_suggestions as (
    select
        *,
        row_number() over (
            partition by event_id, bookmaker_title, market_key, outcome_name, cast(point as string)
            order by last_update desc, suggestion_id desc
        ) as rn
    from {{ ref('fact_bet_suggestions') }}
),

current_suggestions as (
    select
        s.* except (game_state),
        e.game_state
    from latest_suggestions s
    inner join {{ ref('dim_event_state') }} e
        on s.event_id = e.event_id
    where {{ dashboard_event_window('e', false) }}
)

select
    suggestion_id,
    event_id,
    commence_time,
    game_date,
    commence_time_et,
    matchup,
    game_state,
    bookmaker_title,
    market_key,
    outcome_name,
    price,
    point,
    round(implied_probability, 4) as implied_probability,
    round(heuristic_estimated_fair_probability, 4) as heuristic_estimated_fair_probability,
    round(heuristic_edge, 4) as heuristic_edge,
    round(heuristic_expected_value, 4) as heuristic_expected_value,
    -- Legacy aliases are retained while the existing Looker fields are remapped.
    round(estimated_fair_probability, 4) as estimated_fair_probability,
    round(edge, 4) as edge,
    round(expected_value, 4) as expected_value,
    methodology_label,
    confidence_tier,
    rationale,
    last_update
from current_suggestions
where rn = 1
  and confidence_tier in ('high', 'medium')
  and game_state in ('pregame', 'live', 'stale')
