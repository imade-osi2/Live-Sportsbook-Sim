{{ config(materialized='table') }}

select
    game_date,
    game_state,
    confidence_tier,
    count(*) as suggestion_count,
    sum(case when bet_result = 'win' then 1 else 0 end) as win_count,
    sum(case when bet_result = 'loss' then 1 else 0 end) as loss_count,
    round(
        safe_divide(
            sum(case when bet_result = 'win' then 1 else 0 end),
            nullif(sum(case when bet_result in ('win', 'loss') then 1 else 0 end), 0)
        ),
        4
    ) as win_rate,
    round(
        safe_divide(
            sum(case when bet_result = 'win' then 1 else 0 end),
            nullif(sum(case when bet_result in ('win', 'loss') then 1 else 0 end), 0)
        ) * 100,
        2
    ) as win_pct,
    sum(case when clv_result = 'beat_close' then 1 else 0 end) as beat_close_count,
    round(
        safe_divide(
            sum(case when clv_result = 'beat_close' then 1 else 0 end),
            countif(clv_result is not null)
        ),
        4
    ) as beat_close_rate,
    round(
        safe_divide(
            sum(case when clv_result = 'beat_close' then 1 else 0 end),
            countif(clv_result is not null)
        ) * 100,
        2
    ) as beat_close_pct,
    round(avg(heuristic_edge), 4) as avg_heuristic_edge,
    round(avg(heuristic_expected_value), 4) as avg_heuristic_expected_value,
    max(closing_last_update) as closing_data_freshness_timestamp
from {{ ref('fact_bet_evaluation') }}
group by 1, 2, 3
