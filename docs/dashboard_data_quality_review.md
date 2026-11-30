# Dashboard Data Quality Review

## Scope

This review preserves the existing six-row Looker Studio layout and every raw and historical source table. It corrects the curated dbt marts that feed those charts. No source data is deleted, no credentials are stored in the repository, and no billing settings are changed.

## Baseline Findings

Read-only BigQuery reconciliation found these defects in the pre-change marts:

- One event had both `live` and `pregame` rows in `agg_live_market_board`.
- `fact_closing_odds_proxy` had 252 prices observed after the scheduled tipoff.
- `fact_bet_evaluation` had 27 non-final events marked as wins or losses.
- 84 evaluated spread or total rows compared different entry and closing points.

The apparently missing upcoming games were not missing from ingestion. The raw layer contains two priced games on December 4 and two on December 5, but the dashboard marts previously limited pregame data to today and tomorrow. The curated pregame window is now the next seven days.

## Changes

- Added `dim_event_state`, the single event-level source for `pregame`, `live`, `final`, and `historical`. A game is live only after tipoff, with a score and a score update from the prior six hours.
- Rewired `agg_live_market_board` and the live/pregame mix chart to use that canonical state. This prevents a bookmaker-level odds timestamp from changing a game's state.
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
- Live vs Pre-Game Market Mix: use `agg_live_vs_pregame_market_mix.game_count`; `latest_odds_update` is available for freshness display.
- Best Price Gap by Market: retain `avg_gap_pp`; the source now compares equivalent lines only.
- Bookmaker Edge Opportunities: use `avg_heuristic_expected_value` and show its existing `metric_label` in a table tooltip or caption.
- Best Numbers Across Books: retain the table layout; add `best_point`/`worst_point` and `data_freshness_timestamp` if space permits.
- CLV Trend: use `clv_rate` formatted as Percent or `clv_pct` as a number with `%` suffix. Do not apply Percent formatting to `clv_pct`.
- Signals by Confidence: use `signal_count`; it now counts unique suggestion snapshots rather than collapsing markets with the same outcome name.
- Top Suggested Bets: use `heuristic_expected_value` and `methodology_label` where shown.
- Evaluation Snapshot: show `clv_evaluation_status`, `bet_evaluation_status`, and `closing_last_update` to distinguish pending outcomes from evaluated ones.
- Live Game Metrics: use `data_freshness_timestamp`, `score_last_update`, and `odds_last_update`.

## Validation

`docs/reconciliation_queries.sql` contains read-only warehouse checks. dbt tests cover one event state, pre-tipoff closing data, equivalent line matching, premature results, and percentage bounds.

The targeted dbt build completed successfully after the fixes, followed by **15 passing dbt tests**. The post-build BigQuery reconciliation returned:

- `upcoming_events_next_7d = 4`
- `events_with_conflicting_board_states = 0`
- `post_tipoff_closing_prices = 0`
- `premature_win_loss_evaluations = 0`
- `point_mismatched_clv_evaluations = 0`
- `invalid_beat_close_rates = 0`

The rebuilt KPI mart also returns populated odds, score, and suggestion freshness timestamps. The Looker Studio layout was not changed. Browser automation could not attach to the signed-in Looker report on this machine, so the required field-label and format changes are documented above for the report UI rather than applied blindly.

## Remaining Limitations

- The Odds API snapshot cadence means the “close” is the last captured price before scheduled tipoff, not a guaranteed market-wide official closing line.
- The heuristic expected-value fields are presentation signals, not a calibrated predictive model or betting advice.
- Spread and total settlement is intentionally not implemented; only completed moneyline rows receive a win/loss result.
- Looker Studio field labels and formats still need to be updated in the report UI. The existing dashboard layout itself does not need a redesign.
