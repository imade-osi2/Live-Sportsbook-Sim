select
    event_id,
    bookmaker_title,
    market_key,
    outcome_name
from {{ ref('fact_closing_odds_proxy') }}
where closing_last_update > commence_time
