{{ config(materialized='table') }}

select
    game_date,
    countif(clv_result is not null) as evaluated_suggestions,
    round(avg(clv_win_flag), 4) as clv_rate,
    round(avg(clv_win_flag) * 100, 2) as clv_pct,
    max(closing_last_update) as closing_data_freshness_timestamp
from {{ ref('fact_bet_evaluation') }}
where clv_result is not null
group by 1
order by 1
