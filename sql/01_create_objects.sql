-- 01_create_objects.sql | PostgreSQL 18
-- Создаёт схемы, таблицы и ограничения. Описания объектов добавляет 01_comments.sql.
-- Префиксы ограничений: pk_ — PRIMARY KEY, nn_ — NOT NULL, fk_ — FOREIGN KEY, chk_ — CHECK, uq_ — UNIQUE.

CREATE SCHEMA IF NOT EXISTS meta;

CREATE TABLE meta.load_runs (
    load_run_id UUID
        CONSTRAINT nn_meta_load_runs_load_run_id NOT NULL,
    started_at TIMESTAMPTZ
        CONSTRAINT nn_meta_load_runs_started_at NOT NULL,
    finished_at TIMESTAMPTZ DEFAULT NULL,
    status TEXT
        CONSTRAINT nn_meta_load_runs_status NOT NULL,
    received_count INT4
        CONSTRAINT nn_meta_load_runs_received_count NOT NULL,
    written_count INT4
        CONSTRAINT nn_meta_load_runs_written_count NOT NULL,
    error_message TEXT DEFAULT NULL,
    CONSTRAINT pk_meta_load_runs
        PRIMARY KEY (load_run_id),
    CONSTRAINT chk_meta_load_runs_status
        CHECK (status IN ('running', 'success', 'failed')),
    CONSTRAINT chk_meta_load_runs_time_order
        CHECK (finished_at >= started_at)
);

CREATE SCHEMA IF NOT EXISTS raw;

CREATE TABLE raw.products (
    raw_id BIGSERIAL
        CONSTRAINT nn_raw_products_raw_id NOT NULL,
    product_id BIGINT
        CONSTRAINT nn_raw_products_product_id NOT NULL,
    payload JSONB
        CONSTRAINT nn_raw_products_payload NOT NULL,
    loaded_at TIMESTAMPTZ
        CONSTRAINT nn_raw_products_loaded_at NOT NULL,
    load_run_id UUID
        CONSTRAINT nn_raw_products_load_run_id NOT NULL,
    CONSTRAINT pk_raw_products
        PRIMARY KEY (raw_id),
    CONSTRAINT fk_raw_products_load_run_id
        FOREIGN KEY (load_run_id)
        REFERENCES meta.load_runs (load_run_id)
);

CREATE TABLE raw.postings (
    raw_id BIGSERIAL
        CONSTRAINT nn_raw_postings_raw_id NOT NULL,
    scheme TEXT
        CONSTRAINT nn_raw_postings_scheme NOT NULL,
    posting_number TEXT
        CONSTRAINT nn_raw_postings_posting_number NOT NULL,
    payload JSONB
        CONSTRAINT nn_raw_postings_payload NOT NULL,
    loaded_at TIMESTAMPTZ
        CONSTRAINT nn_raw_postings_loaded_at NOT NULL,
    load_run_id UUID
        CONSTRAINT nn_raw_postings_load_run_id NOT NULL,
    CONSTRAINT pk_raw_postings
        PRIMARY KEY (raw_id),
    CONSTRAINT chk_raw_postings_scheme
        CHECK (scheme IN ('FBO', 'FBS')),
    CONSTRAINT fk_raw_postings_load_run_id
        FOREIGN KEY (load_run_id)
        REFERENCES meta.load_runs (load_run_id)
);

CREATE SCHEMA IF NOT EXISTS stg;

CREATE TABLE stg.products (
    product_id BIGINT CONSTRAINT nn_stg_products_product_id NOT NULL,
    offer_id TEXT,
    sku BIGINT,
    name TEXT,
    description_category_id BIGINT,
    type_id BIGINT,
    price NUMERIC,
    currency_code TEXT,
    is_archived BOOLEAN,
    is_autoarchived BOOLEAN,
    product_status TEXT,
    product_updated_at TIMESTAMPTZ,
    source_raw_id BIGINT CONSTRAINT nn_stg_products_source_raw_id NOT NULL,
    source_loaded_at TIMESTAMPTZ CONSTRAINT nn_stg_products_source_loaded_at NOT NULL,
    load_run_id UUID CONSTRAINT nn_stg_products_load_run_id NOT NULL,
    CONSTRAINT pk_stg_products PRIMARY KEY (product_id),
    CONSTRAINT fk_stg_products_source_raw_id FOREIGN KEY (source_raw_id) REFERENCES raw.products (raw_id),
    CONSTRAINT fk_stg_products_load_run_id FOREIGN KEY (load_run_id) REFERENCES meta.load_runs (load_run_id)
);



CREATE TABLE stg.product_stocks (
    product_id BIGINT CONSTRAINT nn_stg_product_stocks_product_id NOT NULL,
    stock_position INTEGER CONSTRAINT nn_stg_product_stocks_stock_position NOT NULL,
    sku BIGINT,
    source TEXT,
    present INTEGER,
    reserved INTEGER,
    source_raw_id BIGINT CONSTRAINT nn_stg_product_stocks_source_raw_id NOT NULL,
    source_loaded_at TIMESTAMPTZ CONSTRAINT nn_stg_product_stocks_source_loaded_at NOT NULL,
    load_run_id UUID CONSTRAINT nn_stg_product_stocks_load_run_id NOT NULL,
    CONSTRAINT pk_stg_product_stocks PRIMARY KEY (product_id, stock_position),
    CONSTRAINT fk_stg_product_stocks_product_id FOREIGN KEY (product_id) REFERENCES stg.products (product_id),
    CONSTRAINT fk_stg_product_stocks_source_raw_id FOREIGN KEY (source_raw_id) REFERENCES raw.products (raw_id),
    CONSTRAINT fk_stg_product_stocks_load_run_id FOREIGN KEY (load_run_id) REFERENCES meta.load_runs (load_run_id)
);


CREATE TABLE stg.product_sources (
    product_id BIGINT CONSTRAINT nn_stg_product_sources_product_id NOT NULL,
    source_position INTEGER CONSTRAINT nn_stg_product_sources_source_position NOT NULL,
    sku BIGINT,
    source TEXT,
    source_raw_id BIGINT CONSTRAINT nn_stg_product_sources_source_raw_id NOT NULL,
    source_loaded_at TIMESTAMPTZ CONSTRAINT nn_stg_product_sources_source_loaded_at NOT NULL,
    load_run_id UUID CONSTRAINT nn_stg_product_sources_load_run_id NOT NULL,
    CONSTRAINT pk_stg_product_sources PRIMARY KEY (product_id, source_position),
    CONSTRAINT fk_stg_product_sources_product_id FOREIGN KEY (product_id) REFERENCES stg.products (product_id),
    CONSTRAINT fk_stg_product_sources_source_raw_id FOREIGN KEY (source_raw_id) REFERENCES raw.products (raw_id),
    CONSTRAINT fk_stg_product_sources_load_run_id FOREIGN KEY (load_run_id) REFERENCES meta.load_runs (load_run_id)
);


CREATE TABLE stg.postings (
    scheme TEXT CONSTRAINT nn_stg_postings_scheme NOT NULL,
    posting_number TEXT CONSTRAINT nn_stg_postings_posting_number NOT NULL,
    order_id BIGINT,
    order_number TEXT,
    status TEXT,
    substatus TEXT,
    created_at TIMESTAMPTZ,
    processing_started_at TIMESTAMPTZ,
    delivering_at TIMESTAMPTZ,
    shipment_date TIMESTAMPTZ,
    source_raw_id BIGINT CONSTRAINT nn_stg_postings_source_raw_id NOT NULL,
    source_loaded_at TIMESTAMPTZ CONSTRAINT nn_stg_postings_source_loaded_at NOT NULL,
    load_run_id UUID CONSTRAINT nn_stg_postings_load_run_id NOT NULL,
    CONSTRAINT pk_stg_postings PRIMARY KEY (scheme, posting_number),
    CONSTRAINT chk_stg_postings_scheme CHECK (scheme IN ('FBO', 'FBS')),
    CONSTRAINT fk_stg_postings_source_raw_id FOREIGN KEY (source_raw_id) REFERENCES raw.postings (raw_id),
    CONSTRAINT fk_stg_postings_load_run_id FOREIGN KEY (load_run_id) REFERENCES meta.load_runs (load_run_id)
);


CREATE TABLE stg.posting_items (
    scheme TEXT CONSTRAINT nn_stg_posting_items_scheme NOT NULL,
    posting_number TEXT CONSTRAINT nn_stg_posting_items_posting_number NOT NULL,
    position_no INTEGER CONSTRAINT nn_stg_posting_items_position_no NOT NULL,
    sku BIGINT,
    offer_id TEXT,
    product_id BIGINT,
    product_name TEXT,
    quantity INTEGER,
    unit_price NUMERIC,
    currency_code TEXT,
    source_raw_id BIGINT CONSTRAINT nn_stg_posting_items_source_raw_id NOT NULL,
    source_loaded_at TIMESTAMPTZ CONSTRAINT nn_stg_posting_items_source_loaded_at NOT NULL,
    load_run_id UUID CONSTRAINT nn_stg_posting_items_load_run_id NOT NULL,
    CONSTRAINT pk_stg_posting_items PRIMARY KEY (scheme, posting_number, position_no),
    CONSTRAINT fk_stg_posting_items_posting FOREIGN KEY (scheme, posting_number) REFERENCES stg.postings (scheme, posting_number),
    CONSTRAINT fk_stg_posting_items_product_id FOREIGN KEY (product_id) REFERENCES stg.products (product_id),
    CONSTRAINT fk_stg_posting_items_source_raw_id FOREIGN KEY (source_raw_id) REFERENCES raw.postings (raw_id),
    CONSTRAINT fk_stg_posting_items_load_run_id FOREIGN KEY (load_run_id) REFERENCES meta.load_runs (load_run_id)
);

CREATE SCHEMA IF NOT EXISTS marts;

CREATE TABLE marts.assortment_performance (
    period_start DATE CONSTRAINT nn_marts_assortment_performance_period_start NOT NULL,
    period_end DATE CONSTRAINT nn_marts_assortment_performance_period_end NOT NULL,
    scheme TEXT CONSTRAINT nn_marts_assortment_performance_scheme NOT NULL,
    sku BIGINT CONSTRAINT nn_marts_assortment_performance_sku NOT NULL,
    currency_code TEXT,
    product_id BIGINT,
    offer_id TEXT,
    product_name TEXT,
    postings_count INTEGER,
    ordered_units INTEGER,
    delivered_units INTEGER,
    cancelled_units INTEGER,
    other_units INTEGER,
    delivered_gross_amount NUMERIC(18,3),
    previous_ordered_units INTEGER,
    ordered_units_change_pct NUMERIC(18,3),
    delivered_gross_share_pct NUMERIC(18,3),
    cancelled_units_share_pct NUMERIC(18,3),
    refreshed_at TIMESTAMPTZ CONSTRAINT nn_marts_assortment_performance_refreshed_at NOT NULL,
    -- Для одного периода, схемы и SKU допускается одна строка с неизвестной валютой.
    CONSTRAINT uq_marts_assortment_performance_grain UNIQUE NULLS NOT DISTINCT (period_start, period_end, scheme, sku, currency_code),
    CONSTRAINT fk_marts_assortment_performance_product_id FOREIGN KEY (product_id) REFERENCES stg.products (product_id)
);

CREATE TABLE marts.stock_overview (
    product_id BIGINT CONSTRAINT nn_marts_stock_overview_product_id NOT NULL,
    sku BIGINT CONSTRAINT nn_marts_stock_overview_sku NOT NULL,
    scheme TEXT CONSTRAINT nn_marts_stock_overview_scheme NOT NULL,
    offer_id TEXT,
    product_name TEXT,
    product_status TEXT,
    present INTEGER,
    reserved INTEGER,
    ordered_units_28d INTEGER,
    avg_daily_ordered_units NUMERIC(18,3),
    period_start DATE CONSTRAINT nn_marts_stock_overview_period_start NOT NULL,
    period_end DATE CONSTRAINT nn_marts_stock_overview_period_end NOT NULL,
    stock_loaded_at TIMESTAMPTZ CONSTRAINT nn_marts_stock_overview_stock_loaded_at NOT NULL,
    refreshed_at TIMESTAMPTZ CONSTRAINT nn_marts_stock_overview_refreshed_at NOT NULL,
    CONSTRAINT uq_marts_stock_overview_grain UNIQUE (product_id, sku, scheme),
    CONSTRAINT fk_marts_stock_overview_product_id FOREIGN KEY (product_id) REFERENCES stg.products (product_id)
);

CREATE TABLE marts.posting_control (
    scheme TEXT CONSTRAINT nn_marts_posting_control_scheme NOT NULL,
    posting_number TEXT CONSTRAINT nn_marts_posting_control_posting_number NOT NULL,
    order_id BIGINT,
    order_number TEXT,
    status TEXT,
    substatus TEXT,
    processing_started_at TIMESTAMPTZ,
    shipment_date TIMESTAMPTZ,
    delivering_at TIMESTAMPTZ,
    positions_count INTEGER,
    total_units INTEGER,
    is_unfinished BOOLEAN,
    unfinished_age_hours NUMERIC(18,3),
    handoff_duration_hours NUMERIC(18,3),
    is_waiting_past_shipment_date BOOLEAN,
    source_loaded_at TIMESTAMPTZ CONSTRAINT nn_marts_posting_control_source_loaded_at NOT NULL,
    refreshed_at TIMESTAMPTZ CONSTRAINT nn_marts_posting_control_refreshed_at NOT NULL,
    CONSTRAINT pk_marts_posting_control PRIMARY KEY (scheme, posting_number),
    CONSTRAINT fk_marts_posting_control_posting FOREIGN KEY (scheme, posting_number) REFERENCES stg.postings (scheme, posting_number)
);
