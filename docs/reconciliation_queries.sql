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

-- 7. The market-mix chart and Games Tracked KPI must use the same canonical event set.
select
    game_state,
    game_count,
    latest_odds_update
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.agg_live_vs_pregame_market_mix`
order by game_state;

select
    active_games,
    bookmakers_tracked,
    odds_last_update,
    score_last_update
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.agg_platform_kpis`;

-- 8. Surface live rows whose score or odds feed is outside the 30-minute freshness window.
select
    event_id,
    matchup,
    game_state,
    score_last_update,
    odds_last_update
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.agg_live_game_metrics`
where data_quality_status != 'fresh';

-- 9. The active price-watch table must not include historical or final events.
select
    event_id,
    current_game_state,
    commence_time
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.agg_live_pregame_price_watch`
where current_game_state not in ('pregame', 'live', 'stale');

-- 10. Surface coverage gaps and odds records that have no canonical event record.
with source_events as (
    select distinct event_id, commence_time
    from `de26-live-sportsbook-sim.de26_sportsbook_analytics.raw_nba_events_api`
),
priced_events as (
    select distinct event_id
    from `de26-live-sportsbook-sim.de26_sportsbook_analytics.agg_latest_real_odds_by_game`
)
select
    date(s.commence_time, 'America/New_York') as game_date_et,
    count(*) as source_event_count,
    countif(p.event_id is not null) as events_with_odds
from source_events s
left join priced_events p
    using (event_id)
where s.commence_time >= timestamp(current_date('America/New_York'), 'America/New_York')
group by 1
order by 1;

select
    o.event_id,
    any_value(o.matchup) as matchup,
    any_value(o.commence_time) as commence_time
from `de26-live-sportsbook-sim.de26_sportsbook_analytics.agg_latest_real_odds_by_game` o
left join `de26-live-sportsbook-sim.de26_sportsbook_analytics.dim_event_state` s
    using (event_id)
where o.commence_time >= timestamp(current_date('America/New_York'), 'America/New_York')
  and o.commence_time < timestamp_add(current_timestamp(), interval 7 day)
  and s.event_id is null
group by o.event_id
order by commence_time;
