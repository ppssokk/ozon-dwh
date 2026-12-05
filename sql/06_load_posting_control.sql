-- 06_load_posting_control.sql | PostgreSQL 18
-- stg.postings + stg.posting_items -> marts.posting_control (выполнять после 03).

BEGIN;

SET LOCAL TIME ZONE 'Europe/Moscow';

LOCK TABLE marts.posting_control IN SHARE ROW EXCLUSIVE MODE;

-- Полная перезапись витрины
DELETE FROM marts.posting_control;

-- Состав отправлений
WITH item_totals AS (
    SELECT
        scheme,
        posting_number,
        COUNT(*)::INTEGER AS positions_count,
        SUM(quantity)::INTEGER AS total_units
    FROM stg.posting_items
    GROUP BY scheme, posting_number
), posting_states AS (
    -- Признак незавершённости
    SELECT
        p.*,
        CASE
            WHEN p.status IS NULL THEN NULL
            ELSE p.status NOT IN (
                'delivered',
                'cancelled',
                'cancelled_from_split_pending'
            )
        END AS is_unfinished
    FROM stg.postings AS p
)
-- Запись витрины (handoff и просрочка отгрузки считаются только для FBS)
INSERT INTO marts.posting_control (
    scheme,
    posting_number,
    order_id,
    order_number,
    status,
    substatus,
    processing_started_at,
    shipment_date,
    delivering_at,
    positions_count,
    total_units,
    is_unfinished,
    unfinished_age_hours,
    handoff_duration_hours,
    is_waiting_past_shipment_date,
    source_loaded_at,
    refreshed_at
)
SELECT
    p.scheme,
    p.posting_number,
    p.order_id,
    p.order_number,
    p.status,
    p.substatus,
    p.processing_started_at,
    p.shipment_date,
    p.delivering_at,
    i.positions_count,
    i.total_units,
    p.is_unfinished,
    CASE
        WHEN p.is_unfinished THEN
            (
                EXTRACT(EPOCH FROM (NOW() - p.processing_started_at))
                / 3600
            )::NUMERIC(18,3)
        ELSE NULL
    END AS unfinished_age_hours,
    CASE
        WHEN p.scheme = 'FBS' THEN
            (
                EXTRACT(EPOCH FROM (p.delivering_at - p.processing_started_at))
                / 3600
            )::NUMERIC(18,3)
        ELSE NULL
    END AS handoff_duration_hours,
    CASE
        WHEN p.scheme = 'FBS' THEN
            p.is_unfinished
            AND p.delivering_at IS NULL
            AND p.shipment_date < NOW()
        ELSE NULL
    END AS is_waiting_past_shipment_date,
    p.source_loaded_at,
    NOW()
FROM posting_states AS p
LEFT JOIN item_totals AS i
    ON i.scheme = p.scheme
   AND i.posting_number = p.posting_number;

COMMIT;
