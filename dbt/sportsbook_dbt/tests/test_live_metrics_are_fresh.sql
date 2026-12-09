select
    event_id,
    matchup,
    game_state,
    data_quality_status
from {{ ref('agg_live_game_metrics') }}
where game_state not in ('live', 'stale')
   or data_quality_status is null
