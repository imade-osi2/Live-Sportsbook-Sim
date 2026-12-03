select
    event_id,
    matchup,
    game_state,
    score_last_update,
    odds_last_update
from {{ ref('agg_live_game_metrics') }}
where game_state != 'live'
   or score_last_update < timestamp_sub(current_timestamp(), interval 30 minute)
   or odds_last_update < timestamp_sub(current_timestamp(), interval 30 minute)
