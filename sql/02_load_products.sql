-- 02_load_products.sql | PostgreSQL 18
-- raw.products -> stg.products, stg.product_sources, stg.product_stocks.

BEGIN;

SET LOCAL TIME ZONE 'Europe/Moscow';

LOCK TABLE stg.products, stg.product_sources, stg.product_stocks IN SHARE ROW EXCLUSIVE MODE;

-- Последний обработанный raw_id (0 при пустом stg)
CREATE TEMP TABLE tmp_watermark ON COMMIT DROP AS
SELECT COALESCE(MAX(source_raw_id), 0) AS max_raw_id
FROM stg.products;

-- Последний успешный снимок каждого нового/обновлённого товара
CREATE TEMP TABLE tmp_products ON COMMIT DROP AS
SELECT DISTINCT ON (r.product_id)
    r.product_id,
    r.payload,
    r.raw_id AS source_raw_id,
    r.loaded_at AS source_loaded_at,
    r.load_run_id
FROM raw.products AS r
JOIN meta.load_runs AS m ON m.load_run_id = r.load_run_id
CROSS JOIN tmp_watermark AS w
WHERE m.status = 'success'
  AND r.raw_id > w.max_raw_id
ORDER BY r.product_id, r.loaded_at DESC, r.raw_id DESC;

-- Основные сведения о товарах
WITH mapped_products AS (
    SELECT
        product_id,
        payload ->> 'offer_id' AS offer_id,
        NULLIF(BTRIM(payload ->> 'sku'), '')::BIGINT AS sku,
        payload ->> 'name' AS name,
        NULLIF(BTRIM(payload ->> 'description_category_id'), '')::BIGINT AS description_category_id,
        NULLIF(BTRIM(payload ->> 'type_id'), '')::BIGINT AS type_id,
        NULLIF(BTRIM(payload ->> 'price'), '')::NUMERIC AS price,
        payload ->> 'currency_code' AS currency_code,
        (payload ->> 'is_archived')::BOOLEAN AS is_archived,
        (payload ->> 'is_autoarchived')::BOOLEAN AS is_autoarchived,
        payload #>> '{statuses,status}' AS product_status,
        NULLIF(BTRIM(payload ->> 'updated_at'), '')::TIMESTAMPTZ AS product_updated_at,
        source_raw_id,
        source_loaded_at,
        load_run_id
    FROM tmp_products
)
INSERT INTO stg.products (
    product_id,
    offer_id,
    sku,
    name,
    description_category_id,
    type_id,
    price,
    currency_code,
    is_archived,
    is_autoarchived,
    product_status,
    product_updated_at,
    source_raw_id,
    source_loaded_at,
    load_run_id
)
SELECT
    product_id,
    offer_id,
    sku,
    name,
    description_category_id,
    type_id,
    price,
    currency_code,
    is_archived,
    is_autoarchived,
    product_status,
    product_updated_at,
    source_raw_id,
    source_loaded_at,
    load_run_id
FROM mapped_products
ORDER BY product_id
ON CONFLICT (product_id) DO UPDATE SET
    offer_id = EXCLUDED.offer_id,
    sku = EXCLUDED.sku,
    name = EXCLUDED.name,
    description_category_id = EXCLUDED.description_category_id,
    type_id = EXCLUDED.type_id,
    price = EXCLUDED.price,
    currency_code = EXCLUDED.currency_code,
    is_archived = EXCLUDED.is_archived,
    is_autoarchived = EXCLUDED.is_autoarchived,
    product_status = EXCLUDED.product_status,
    product_updated_at = EXCLUDED.product_updated_at,
    source_raw_id = EXCLUDED.source_raw_id,
    source_loaded_at = EXCLUDED.source_loaded_at,
    load_run_id = EXCLUDED.load_run_id;

-- Накопительный справочник SKU из новых снимков raw.products
INSERT INTO stg.product_sources (product_id, sku, source, source_raw_id)
SELECT
    r.product_id,
    NULLIF(BTRIM(s.item ->> 'sku'), '')::BIGINT AS sku,
    s.item ->> 'source' AS source,
    MIN(r.raw_id) AS source_raw_id
FROM raw.products AS r
JOIN meta.load_runs AS m ON m.load_run_id = r.load_run_id
CROSS JOIN tmp_watermark AS w
CROSS JOIN LATERAL jsonb_array_elements(
    NULLIF(r.payload -> 'sources', 'null'::JSONB)
) AS s(item)
WHERE m.status = 'success'
  AND r.raw_id > w.max_raw_id
  AND NULLIF(BTRIM(s.item ->> 'sku'), '') IS NOT NULL
GROUP BY r.product_id, sku, source
ON CONFLICT (product_id, sku, source) DO NOTHING;

-- Остатки (раскрываются отдельно от sources, чтобы не множить строки)
DELETE FROM stg.product_stocks AS s
USING tmp_products AS t
WHERE s.product_id = t.product_id;

INSERT INTO stg.product_stocks (
    product_id,
    stock_position,
    sku,
    source,
    present,
    reserved,
    source_raw_id,
    source_loaded_at,
    load_run_id
)
SELECT
    t.product_id,
    s.position::INTEGER,
    NULLIF(BTRIM(s.item ->> 'sku'), '')::BIGINT,
    s.item ->> 'source',
    NULLIF(BTRIM(s.item ->> 'present'), '')::INTEGER,
    NULLIF(BTRIM(s.item ->> 'reserved'), '')::INTEGER,
    t.source_raw_id,
    t.source_loaded_at,
    t.load_run_id
FROM tmp_products AS t
CROSS JOIN LATERAL jsonb_array_elements(
    COALESCE(t.payload #> '{stocks,stocks}', 'null'::JSONB)
) WITH ORDINALITY AS s(item, position);

COMMIT;
