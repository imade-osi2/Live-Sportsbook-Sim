{{ config(materialized='table') }}

select
    confidence_tier,
    market_key,
    countif(clv_evaluation_status = 'evaluated') as evaluated_suggestions,
    sum(case when clv_result = 'beat_close' then 1 else 0 end) as beat_close_count,
    sum(case when clv_result = 'push_close' then 1 else 0 end) as push_close_count,
    sum(case when clv_result = 'lost_close' then 1 else 0 end) as lost_close_count,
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
group by 1, 2
