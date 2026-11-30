select
    suggestion_id
from {{ ref('fact_bet_evaluation') }}
where bet_result is not null
  and completed is not true
