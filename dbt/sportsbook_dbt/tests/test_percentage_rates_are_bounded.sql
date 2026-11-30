select
    'agg_clv_kpis' as model_name
from {{ ref('agg_clv_kpis') }}
where beat_close_rate not between 0 and 1

union all

select
    'agg_clv_trend' as model_name
from {{ ref('agg_clv_trend') }}
where clv_rate not between 0 and 1
