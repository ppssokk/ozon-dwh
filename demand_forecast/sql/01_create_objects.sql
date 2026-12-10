-- 01_create_objects.sql | PostgreSQL 18
-- Таблицы аналитической надстройки прогнозирования спроса (создаются поверх схемы marts).

CREATE TABLE IF NOT EXISTS marts.daily_demand_features (
    order_date DATE NOT NULL,
    product_id BIGINT NOT NULL,
    product_name TEXT,
    description_category_id BIGINT,
    type_id BIGINT,
    ordered_units INTEGER NOT NULL,
    delivered_units INTEGER NOT NULL,
    cancelled_units INTEGER NOT NULL,
    postings_count INTEGER NOT NULL,
    avg_unit_price NUMERIC(18,3),
    last_known_price NUMERIC(18,3),
    fbo_share NUMERIC(6,4),
    last_known_fbo_share NUMERIC(6,4),
    day_of_week SMALLINT NOT NULL,
    is_weekend BOOLEAN NOT NULL,
    month_num SMALLINT NOT NULL,
    lag_1d_units INTEGER,
    lag_7d_units INTEGER,
    ma_7d_units NUMERIC(18,3),
    ma_28d_units NUMERIC(18,3),
    refreshed_at TIMESTAMPTZ NOT NULL,
    CONSTRAINT pk_marts_daily_demand_features
        PRIMARY KEY (order_date, product_id),
    CONSTRAINT fk_marts_daily_demand_features_product_id
        FOREIGN KEY (product_id) REFERENCES stg.products (product_id)
);
