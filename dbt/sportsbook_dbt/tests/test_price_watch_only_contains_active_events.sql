select
    event_id,
    current_game_state,
    commence_time
from {{ ref('agg_live_pregame_price_watch') }}
where current_game_state not in ('pregame', 'live', 'stale')
