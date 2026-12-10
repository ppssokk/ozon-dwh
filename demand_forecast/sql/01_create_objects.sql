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

CREATE TABLE IF NOT EXISTS meta.forecast_runs (
    forecast_run_id UUID NOT NULL,
    started_at TIMESTAMPTZ NOT NULL,
    finished_at TIMESTAMPTZ,
    status TEXT NOT NULL,
    model_name TEXT NOT NULL,
    train_start_date DATE,
    train_end_date DATE,
    horizon_weeks SMALLINT NOT NULL,
    products_count INTEGER NOT NULL,
    r2 NUMERIC(8,4),
    adj_r2 NUMERIC(8,4),
    test_mae NUMERIC(18,3),
    test_rmse NUMERIC(18,3),
    test_mape NUMERIC(8,3),
    error_message TEXT,
    CONSTRAINT pk_meta_forecast_runs
        PRIMARY KEY (forecast_run_id),
    CONSTRAINT chk_meta_forecast_runs_status
        CHECK (status IN ('running', 'success', 'failed')),
    CONSTRAINT chk_meta_forecast_runs_time_order
        CHECK (finished_at >= started_at)
);

CREATE TABLE IF NOT EXISTS marts.demand_forecast (
    product_id BIGINT NOT NULL,
    forecast_week_start DATE NOT NULL,
    horizon_week SMALLINT NOT NULL,
    predicted_units NUMERIC(18,3) NOT NULL,
    ci_lower NUMERIC(18,3) NOT NULL,
    ci_upper NUMERIC(18,3) NOT NULL,
    pi_lower NUMERIC(18,3) NOT NULL,
    pi_upper NUMERIC(18,3) NOT NULL,
    assumed_price NUMERIC(18,3),
    forecast_run_id UUID NOT NULL,
    refreshed_at TIMESTAMPTZ NOT NULL,
    CONSTRAINT pk_marts_demand_forecast
        PRIMARY KEY (product_id, forecast_week_start),
    CONSTRAINT fk_marts_demand_forecast_product_id
        FOREIGN KEY (product_id) REFERENCES stg.products (product_id),
    CONSTRAINT fk_marts_demand_forecast_run_id
        FOREIGN KEY (forecast_run_id) REFERENCES meta.forecast_runs (forecast_run_id)
);
