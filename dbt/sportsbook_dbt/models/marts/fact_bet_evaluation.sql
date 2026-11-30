{{ config(
    materialized='table',
    partition_by={"field": "game_date", "data_type": "date"},
    cluster_by=["event_id", "bookmaker_title", "market_key", "bet_result"]
) }}

with latest_results as (
    select
        event_id,
        home_score,
        away_score,
        completed,
        case
            when home_score > away_score then home_team
            when away_score > home_score then away_team
            else 'push'
        end as winning_team
    from {{ ref('fact_final_game_results') }}
),

suggestions as (
    select
        coalesce(
            s.suggestion_id,
            to_hex(md5(concat(
                cast(s.event_id as string), '|',
                s.bookmaker_title, '|',
                s.market_key, '|',
                s.outcome_name, '|',
                coalesce(cast(s.point as string), 'no_point'), '|',
                cast(s.last_update as string)
            )))
        ) as suggestion_id,
        s.* except (suggestion_id, commence_time),
        coalesce(s.commence_time, e.commence_time) as commence_time
    from {{ ref('fact_bet_suggestions') }} s
    inner join {{ ref('dim_events') }} e
        on s.event_id = e.event_id
)

select
    s.suggestion_id,
    s.event_id,
    s.commence_time,
    s.game_date,
    s.commence_time_et,
    s.matchup,
    s.game_state,
    s.bookmaker_title,
    s.market_key,
    s.outcome_name,
    s.price as suggested_price,
    s.point as suggested_point,
    s.last_update as entry_last_update,
    s.implied_probability,
    s.heuristic_estimated_fair_probability,
    s.heuristic_edge,
    s.estimated_fair_probability,
    s.edge,
    s.heuristic_expected_value,
    s.expected_value,
    s.confidence_tier,
    s.rationale,
    c.closing_price_proxy,
    c.closing_point_proxy,
    c.closing_last_update,

    case
        when s.last_update >= s.commence_time then null
        when s.commence_time > current_timestamp() then null
        when c.event_id is null then null
        when s.price > c.closing_price_proxy then 'beat_close'
        when s.price = c.closing_price_proxy then 'push_close'
        else 'lost_close'
    end as clv_result,

    case
        when s.last_update < s.commence_time
             and s.commence_time <= current_timestamp()
             and c.event_id is not null
            then if(s.price > c.closing_price_proxy, 1, 0)
    end as clv_win_flag,

    case
        when s.last_update >= s.commence_time then 'not_eligible_live_entry'
        when s.commence_time > current_timestamp() then 'pending_tipoff'
        when c.event_id is null then 'closing_price_unavailable'
        else 'evaluated'
    end as clv_evaluation_status,

    r.home_score,
    r.away_score,
    r.completed,
    r.winning_team,

    case
        when r.completed is not true then null
        when s.market_key = 'h2h' and s.outcome_name = r.winning_team then 'win'
        when s.market_key = 'h2h' then 'loss'
        else null
    end as bet_result,

    case
        when r.completed is not true then 'pending_final'
        when s.market_key = 'h2h' then 'evaluated'
        else 'not_scored_market'
    end as bet_evaluation_status

from suggestions s
left join {{ ref('fact_closing_odds_proxy') }} c
    on s.event_id = c.event_id
   and s.bookmaker_title = c.bookmaker_title
   and s.market_key = c.market_key
   and s.outcome_name = c.outcome_name
   and (
        s.point = c.closing_point_proxy
        or (s.point is null and c.closing_point_proxy is null)
   )
left join latest_results r
    on s.event_id = r.event_id
