{{ config(
    materialized = 'table',
    partition_by = {'field': 'transaction_date', 'data_type': 'date', 'granularity': 'day'},
    labels = {'layer': 'silver', 'source': 'ga4'}
) }}

-- Silver: 1 wiersz = 1 transakcja (transaction_id). Deduplikacja podwojnie wyslanych purchase.
-- Purchase bez transaction_id (450 eventow od 2020-11-10, bez value, 448 z koszykiem) = osobne transakcje
-- z kluczem zastepczym 'noid-' + event_key i flaga is_id_missing; revenue zostaje NULL (kwota nieznana, nie 0).
-- Bez klucza zastepczego partition by transaction_id wrzucal wszystkie NULL do jednej grupy -> 450 zakupow w 1 wierszu.

with purchases as (
    select
        coalesce(transaction_id, concat('noid-', event_key))   as transaction_id,
        transaction_id is null                                  as is_id_missing,
        event_date  as transaction_date,
        event_ts as transaction_ts,
        session_key,
        event_key, 
        user_pseudo_id,
        value as revenue,   -- value zamiast ecommerce.purchase_revenue: w probce purchase_revenue jest zaokraglony do pelnych jednostek
        tax, 
        currency,
        count(*) over (partition by coalesce(transaction_id, concat('noid-', event_key)))  as purchase_event_count
    from {{ ref('slv_ga4__events') }}
    where event_name = 'purchase'
)

select *
from purchases
qualify row_number() over (partition by transaction_id order by transaction_ts, event_key) = 1