select
    event_id
from {{ ref('agg_live_market_board') }}
group by 1
having count(distinct game_state) > 1
