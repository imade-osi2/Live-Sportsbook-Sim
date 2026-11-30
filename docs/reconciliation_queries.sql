-- Read-only BigQuery reconciliation checks for the dashboard marts.
-- Set the project and dataset in the table names if this is run outside the dev profile.

-- 1. Confirm future events have an odds record and distinguish source gaps from display-window gaps.
select
    e.game_date,
    count(*) as scheduled_events,
    countif(o.event_id is not null) as events_with_odds,
    countif(o.event_id is null) as events_without_odds,
    min(e.commence_time) as first_tipoff,
    max(e.commence_time) as last_tipoff
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.dim_events` e
left join (
    select distinct event_id
    from `de26-live-sportsbook-sim.de26_sportsbook_analytics.agg_latest_real_odds_by_game`
) o
    using (event_id)
where e.commence_time > current_timestamp()
group by 1
order by 1;

-- 2. There must be exactly one displayed state per event.
select
    event_id,
    count(distinct game_state) as game_state_count
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.agg_live_market_board`
group by 1
having count(distinct game_state) > 1;

-- 3. Closing snapshots must never be observed after scheduled tipoff.
select
    c.event_id,
    c.bookmaker_title,
    c.market_key,
    c.outcome_name,
    c.closing_last_update,
    c.commence_time
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.fact_closing_odds_proxy` c
where c.closing_last_update > c.commence_time;

-- 4. Evaluated spread/total signals must use the exact same point at entry and close.
select
    suggestion_id,
    event_id,
    market_key,
    suggested_point,
    closing_point_proxy
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.fact_bet_evaluation`
where clv_result is not null
  and market_key in ('spreads', 'totals')
  and (
      suggested_point != closing_point_proxy
      or suggested_point is null
      or closing_point_proxy is null
  );

-- 5. A win/loss must never be emitted before a final score is available.
select
    suggestion_id,
    event_id,
    bet_result,
    completed
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.fact_bet_evaluation`
where bet_result is not null
  and completed is not true;

-- 6. Rates are unit-interval fields; *_pct fields are display-ready percentage points.
select
    beat_close_rate,
    beat_close_pct,
    evaluated_suggestions,
    closing_data_freshness_timestamp
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.agg_clv_kpis`;
