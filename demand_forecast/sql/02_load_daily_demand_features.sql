-- 02_load_daily_demand_features.sql | PostgreSQL 18
-- stg -> marts.daily_demand_features (дневные признаки спроса по товарам, по МСК).

BEGIN;

SET LOCAL TIME ZONE 'Europe/Moscow';

LOCK TABLE marts.daily_demand_features IN SHARE ROW EXCLUSIVE MODE;

-- Полная перезапись витрины
DELETE FROM marts.daily_demand_features;

-- Дневные продажи по товарам за полные календарные дни по МСК
WITH cutoff AS (
    -- Отсечка по МСК: не позже дня последней загрузки отправлений, чтобы исключить неполные/нулевые хвостовые дни
    SELECT
        LEAST(NOW()::DATE, MAX(source_loaded_at)::DATE) AS cutoff_date
    FROM stg.postings
), daily_sales AS (
    SELECT
        p.processing_started_at::DATE AS order_date,
        i.product_id,
        SUM(i.quantity)::INTEGER AS ordered_units,
        COALESCE(SUM(i.quantity) FILTER (WHERE p.status = 'delivered'), 0)::INTEGER AS delivered_units,
        COALESCE(SUM(i.quantity) FILTER (WHERE p.status = 'cancelled'), 0)::INTEGER AS cancelled_units,
        COUNT(DISTINCT (p.scheme, p.posting_number))::INTEGER AS postings_count,
        (
            SUM(i.quantity * i.unit_price)
            / NULLIF(SUM(i.quantity) FILTER (WHERE i.unit_price IS NOT NULL), 0)
        )::NUMERIC(18,3) AS avg_unit_price,
        (
            COALESCE(SUM(i.quantity) FILTER (WHERE p.scheme = 'FBO'), 0)::NUMERIC
            / NULLIF(SUM(i.quantity), 0)
        )::NUMERIC(6,4) AS fbo_share
    FROM stg.posting_items AS i
    JOIN stg.postings AS p
      ON p.scheme = i.scheme
     AND p.posting_number = i.posting_number
    CROSS JOIN cutoff AS ct
    WHERE i.product_id IS NOT NULL
      AND ct.cutoff_date IS NOT NULL
      AND p.processing_started_at < ct.cutoff_date::TIMESTAMPTZ
    GROUP BY p.processing_started_at::DATE, i.product_id
), product_bounds AS (
    -- Границы календаря: от первой продажи товара до последнего полного дня по МСК
    SELECT
        s.product_id,
        MIN(s.order_date) AS first_order_date,
        (ct.cutoff_date - 1) AS last_order_date
    FROM daily_sales AS s
    CROSS JOIN cutoff AS ct
    GROUP BY s.product_id, ct.cutoff_date
), calendar_grid AS (
    -- Непрерывный дневной ряд для каждого продававшегося товара
    SELECT
        g.order_date::DATE AS order_date,
        b.product_id
    FROM product_bounds AS b
    CROSS JOIN LATERAL generate_series(
        b.first_order_date,
        b.last_order_date,
        INTERVAL '1 day'
    ) AS g(order_date)
), joined_series AS (
    -- Сборка фактов на календарную сетку и разметка групп для протяжки цены и FBO
    SELECT
        c.order_date,
        c.product_id,
        COALESCE(s.ordered_units, 0) AS ordered_units,
        COALESCE(s.delivered_units, 0) AS delivered_units,
        COALESCE(s.cancelled_units, 0) AS cancelled_units,
        COALESCE(s.postings_count, 0) AS postings_count,
        s.avg_unit_price,
        s.fbo_share,
        COUNT(s.avg_unit_price) OVER (
            PARTITION BY c.product_id
            ORDER BY c.order_date
        ) AS price_grp,
        COUNT(s.fbo_share) OVER (
            PARTITION BY c.product_id
            ORDER BY c.order_date
        ) AS fbo_grp
    FROM calendar_grid AS c
    LEFT JOIN daily_sales AS s
      ON s.order_date = c.order_date
     AND s.product_id = c.product_id
), enriched AS (
    -- Протяжка последней известной цены и FBO, календарь и лаги строго по прошлым дням
    SELECT
        j.order_date,
        j.product_id,
        j.ordered_units,
        j.delivered_units,
        j.cancelled_units,
        j.postings_count,
        j.avg_unit_price,
        MAX(j.avg_unit_price) OVER (
            PARTITION BY j.product_id, j.price_grp
        ) AS last_known_price,
        j.fbo_share,
        MAX(j.fbo_share) OVER (
            PARTITION BY j.product_id, j.fbo_grp
        ) AS last_known_fbo_share,
        EXTRACT(ISODOW FROM j.order_date)::SMALLINT AS day_of_week,
        EXTRACT(ISODOW FROM j.order_date) IN (6, 7) AS is_weekend,
        EXTRACT(MONTH FROM j.order_date)::SMALLINT AS month_num,
        LAG(j.ordered_units, 1) OVER (
            PARTITION BY j.product_id
            ORDER BY j.order_date
        ) AS lag_1d_units,
        LAG(j.ordered_units, 7) OVER (
            PARTITION BY j.product_id
            ORDER BY j.order_date
        ) AS lag_7d_units,
        CASE
            WHEN COUNT(*) OVER (
                PARTITION BY j.product_id
                ORDER BY j.order_date
                ROWS BETWEEN 7 PRECEDING AND 1 PRECEDING
            ) = 7 THEN
                AVG(j.ordered_units) OVER (
                    PARTITION BY j.product_id
                    ORDER BY j.order_date
                    ROWS BETWEEN 7 PRECEDING AND 1 PRECEDING
                )::NUMERIC(18,3)
            ELSE NULL
        END AS ma_7d_units,
        CASE
            WHEN COUNT(*) OVER (
                PARTITION BY j.product_id
                ORDER BY j.order_date
                ROWS BETWEEN 28 PRECEDING AND 1 PRECEDING
            ) = 28 THEN
                AVG(j.ordered_units) OVER (
                    PARTITION BY j.product_id
                    ORDER BY j.order_date
                    ROWS BETWEEN 28 PRECEDING AND 1 PRECEDING
                )::NUMERIC(18,3)
            ELSE NULL
        END AS ma_28d_units
    FROM joined_series AS j
)
INSERT INTO marts.daily_demand_features (
    order_date,
    product_id,
    product_name,
    description_category_id,
    type_id,
    ordered_units,
    delivered_units,
    cancelled_units,
    postings_count,
    avg_unit_price,
    last_known_price,
    fbo_share,
    last_known_fbo_share,
    day_of_week,
    is_weekend,
    month_num,
    lag_1d_units,
    lag_7d_units,
    ma_7d_units,
    ma_28d_units,
    refreshed_at
)
SELECT
    e.order_date,
    e.product_id,
    p.name,
    p.description_category_id,
    p.type_id,
    e.ordered_units,
    e.delivered_units,
    e.cancelled_units,
    e.postings_count,
    e.avg_unit_price,
    e.last_known_price,
    e.fbo_share,
    e.last_known_fbo_share,
    e.day_of_week,
    e.is_weekend,
    e.month_num,
    e.lag_1d_units,
    e.lag_7d_units,
    e.ma_7d_units,
    e.ma_28d_units,
    CURRENT_TIMESTAMP
FROM enriched AS e
JOIN stg.products AS p
  ON p.product_id = e.product_id;

COMMIT;
