{% macro dashboard_event_window(state_alias='s', include_final=true) -%}
(
    (
        {{ state_alias }}.game_state in (
            'live',
            'stale'{% if include_final %}, 'final'{% endif %}
        )
        and {{ state_alias }}.game_date = current_date("America/New_York")
    )
    or (
        {{ state_alias }}.game_state = 'pregame'
        and {{ state_alias }}.commence_time >= current_timestamp()
        and {{ state_alias }}.commence_time < timestamp_add(current_timestamp(), interval 7 day)
    )
)
{%- endmacro %}

{% macro dashboard_source_window(event_alias='o') -%}
(
    {{ event_alias }}.commence_time >= timestamp(
        current_date("America/New_York"),
        "America/New_York"
    )
    and {{ event_alias }}.commence_time < timestamp_add(current_timestamp(), interval 7 day)
)
{%- endmacro %}
