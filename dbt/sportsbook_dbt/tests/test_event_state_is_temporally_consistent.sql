select
    event_id,
    game_state,
    commence_time,
    completed
from {{ ref('dim_event_state') }}
where (game_state = 'pregame' and commence_time <= current_timestamp())
   or (game_state in ('live', 'stale') and commence_time > current_timestamp())
   or (game_state = 'final' and completed is not true)
