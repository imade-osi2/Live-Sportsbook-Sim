# Dashboard Data Quality Review

## Scope

This review preserves the existing six-row Looker Studio layout and every raw and historical source table. It corrects the curated dbt marts that feed those charts. No source data is deleted, no credentials are stored in the repository, and no billing settings are changed.

## Baseline Findings

Read-only BigQuery reconciliation found these defects in the pre-change marts:

- One event had both `live` and `pregame` rows in `agg_live_market_board`.
- `fact_closing_odds_proxy` had 252 prices observed after the scheduled tipoff.
- `fact_bet_evaluation` had 27 non-final events marked as wins or losses.
- 84 evaluated spread or total rows compared different entry and closing points.

The first review found four upcoming games in the next seven days and widened the display window to seven days. A follow-up reconciliation on November 30 found a separate source-coverage issue: the latest raw event capture was at `2026-11-29 06:22:42 UTC`, and it contained only two games on December 4 and two on December 5. It contains no events for November 30 through December 3, even though the public NBA schedule has 7, 8, 11, and 3 games on those dates respectively. This is an upstream The Odds API ingestion/response gap, not a Looker filter or a dbt exclusion. No missing events are fabricated by the marts.

The same reconciliation found an odds-only event for Oklahoma City Thunder vs Brooklyn Nets on December 1. It existed in `agg_latest_real_odds_by_game` but not in the canonical event dimension, which is why the prior KPI could show five tracked games while the state-driven market mix showed four.

The two rows shown as live in the report were also stale source snapshots rather than live games. Their last score update was `2026-11-30 02:40:43 UTC` with first-quarter-like scores of 50–59 and 27–25. A public schedule reconciliation confirmed that Clippers at Warriors finished 103–105 and Timberwolves at Kings finished 116–98.

## Changes

- Added `dim_event_state`, the single event-level source for `pregame`, `live`, `final`, `stale`, and `historical`. A game is live only after tipoff; a non-final same-day event with a missing, incomplete, or older-than-30-minute score is explicitly `stale` instead of being presented as current live data.
- Added the shared `dashboard_event_window` macro so every dashboard mart includes today's live/stale/final events and the next seven days of future pregame events using Eastern Time consistently.
- Rewired `agg_live_market_board`, the live/pregame mix, and the Games Tracked KPI to use the canonical event population. This prevents a bookmaker-level odds timestamp or an odds-only event from changing a game's dashboard state/count.
- Kept active games in `agg_live_game_metrics` even when score or odds data is stale or missing. The 30-minute rule now drives `score_data_status`, `odds_data_status`, and `data_quality_status`, so stale rows are visible and labeled rather than silently dropped.
- Updated best-price comparisons to partition spreads and totals by `point`. The best and worst price now always refer to the same line.
- Added pre-tipoff closing snapshots in `fact_closing_odds_proxy`. The evaluation mart only evaluates a pregame entry when a matching pre-tipoff closing price exists.
- Kept live entries out of CLV and withheld `bet_result` until `completed = true`.
- Made `fact_bet_suggestions` incremental by `suggestion_id`, so a normal dbt run adds current signals without erasing prior suggestion records. Do not use `--full-refresh` on this model without an explicit archival/backfill plan.
- Added explicit `*_rate` fields for values in `[0, 1]` and `*_pct` fields for display-ready percentage points. CLV denominators now include only evaluated signals.
- Added `heuristic_*` fields plus a methodology label. The older expected-value aliases remain temporarily for dashboard compatibility, but they should be labeled as heuristic estimates in Looker Studio.
- Added source timestamps to the chart marts and `data_freshness_timestamp` to the live metrics and best-price outputs.

## Looker Field Mapping

Keep the existing chart positions and titles. Update only the referenced fields after the dbt run:

- KPI row: use `beat_close_rate` with Looker type **Percent**, or `beat_close_pct` with type **Number** and a `%` suffix. Rename the expected-value scorecard to **Avg Heuristic Expected Value** and use `avg_heuristic_expected_value`.
- Live vs Pre-Game Market Mix: use `agg_live_vs_pregame_market_mix.game_state` as the dimension and `game_count` as the metric. It includes today's live/stale/final games and canonical pregame events in the next seven days; `latest_odds_update` is available for freshness display.
- Games Tracked: use `agg_platform_kpis.active_games`. It now counts the same canonical today-plus-seven-day event population as the mix chart, rather than counting an odds row that has no event record. Keep **Bookmakers Tracked** mapped to `bookmakers_tracked`; it counts all books with a price in the same Eastern-time source window, independently of the canonical game count.
- Best Price Gap by Market: retain `avg_gap_pp`; the source now compares equivalent lines only.
- Bookmaker Edge Opportunities: use `avg_heuristic_expected_value` and show its existing `metric_label` in a table tooltip or caption.
- Best Numbers Across Books: retain the table layout; add `best_point`/`worst_point` and `data_freshness_timestamp` if space permits.
- CLV Trend: use `clv_rate` formatted as Percent or `clv_pct` as a number with `%` suffix. Do not apply Percent formatting to `clv_pct`.
- Signals by Confidence: use `signal_count`; it now counts unique suggestion snapshots rather than collapsing markets with the same outcome name.
- Top Suggested Bets: use `heuristic_expected_value` and `methodology_label` where shown.
- Evaluation Snapshot: show `clv_evaluation_status`, `bet_evaluation_status`, and `closing_last_update` to distinguish pending outcomes from evaluated ones.
- Live Game Metrics: use `data_freshness_timestamp`, `score_last_update`, `odds_last_update`, and `data_quality_status`. Active games remain visible when a feed is stale or missing, but the status makes that condition explicit.
- Live & Pre-Game Price Watch Table: change the source to `agg_live_pregame_price_watch`. Use `current_game_state` rather than the historical `game_state`, and retain the existing suggested/closing price, CLV, and result columns. This preserves the full historical `fact_bet_evaluation` table for evaluation while showing current live/stale events or canonical pregame events in the dashboard table.

## Validation

`docs/reconciliation_queries.sql` contains read-only warehouse checks. dbt tests cover one event state, pre-tipoff closing data, equivalent line matching, premature results, and percentage bounds.

The initial targeted dbt build completed successfully after the first set of fixes, followed by **15 passing dbt tests**. Its post-build BigQuery reconciliation returned:

- `upcoming_events_next_7d = 4`
- `events_with_conflicting_board_states = 0`
- `post_tipoff_closing_prices = 0`
- `premature_win_loss_evaluations = 0`
- `point_mismatched_clv_evaluations = 0`
- `invalid_beat_close_rates = 0`

The latest refresh loaded 7 event rows, 300 odds rows, and 8 score rows into Postgres, then 51 events, 19,530 odds rows, and 297 score rows into BigQuery. The affected graph rebuilt successfully after one qualifier correction, and the full suite completed with **21 passing dbt tests**. The post-run reconciliation returned:

- `game_state = live: 2` and `game_state = pregame: 5` in the canonical state table and market mix.
- `active_games = 7`, `bookmakers_tracked = 9`, and `total_suggestions = 159` in the KPI mart.
- `live_metric_games = 2` and `live_metric_rows = 24`; all rows have explicit freshness status.
- `agg_best_price_by_outcome` contains 80 rows across all 7 current events.
- `agg_live_pregame_price_watch` contains 70 live rows and 406 pregame rows.

A read-only comparison with the current public NBA scoreboard found all three current matchups, including the two in-progress games. The Odds API score snapshot lagged the public scoreboard's displayed scores, even though its `last_update` timestamp was within the 30-minute window; this is reported as a source reconciliation discrepancy rather than silently corrected or fabricated in the warehouse.

The full set of read-only follow-up queries, including source-coverage and orphaned-odds checks, is in `docs/reconciliation_queries.sql`.

The rebuilt KPI mart also returns populated odds, score, and suggestion freshness timestamps. The Looker Studio layout was not changed. Browser automation could not attach to the signed-in Looker report on this machine, so the required field-label and format changes are documented above for the report UI rather than applied blindly.

## Remaining Limitations

- The Odds API snapshot cadence means the “close” is the last captured price before scheduled tipoff, not a guaranteed market-wide official closing line.
- When the Odds API key is exhausted or its event response is incomplete, the dashboard cannot show the full NBA slate. The dashboard now exposes stale or missing live data instead of presenting it as current, but a complete upcoming slate still requires a successful event ingestion or an explicitly approved secondary schedule source.
- The heuristic expected-value fields are presentation signals, not a calibrated predictive model or betting advice.
- Spread and total settlement is intentionally not implemented; only completed moneyline rows receive a win/loss result.
- Looker Studio field labels and formats still need to be updated in the report UI. The existing dashboard layout itself does not need a redesign.
