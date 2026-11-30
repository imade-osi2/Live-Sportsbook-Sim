{{ config(materialized='table') }}

select
    bookmaker_title,
    count(distinct suggestion_id) as opportunity_count,
    round(avg(heuristic_expected_value), 4) as avg_heuristic_expected_value,
    round(avg(heuristic_edge), 4) as avg_heuristic_edge,
    'Heuristic expected value, not a predictive model' as metric_label,
    max(last_update) as data_freshness_timestamp
from {{ ref('agg_suggested_bets_board') }}
where confidence_tier in ('high', 'medium')
  and game_state in ('pregame', 'live')
  and commence_time >= current_timestamp()
  and commence_time < timestamp_add(current_timestamp(), interval 7 day)
group by 1
order by opportunity_count desc, avg_heuristic_expected_value desc
