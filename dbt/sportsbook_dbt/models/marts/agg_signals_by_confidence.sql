{{ config(materialized='table') }}

select
    confidence_tier,
    market_key,
    count(distinct suggestion_id) as signal_count,
    max(last_update) as data_freshness_timestamp
from {{ ref('agg_suggested_bets_board') }}
where game_state in ('pregame', 'live')
  and commence_time >= current_timestamp()
  and commence_time < timestamp_add(current_timestamp(), interval 7 day)
group by 1, 2
order by
    case confidence_tier
        when 'high' then 1
        when 'medium' then 2
        when 'low' then 3
        else 4
    end,
    market_key
