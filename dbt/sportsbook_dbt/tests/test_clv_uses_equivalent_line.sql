select
    suggestion_id
from {{ ref('fact_bet_evaluation') }}
where clv_result is not null
  and market_key in ('spreads', 'totals')
  and (
      suggested_point != closing_point_proxy
      or suggested_point is null
      or closing_point_proxy is null
  )
