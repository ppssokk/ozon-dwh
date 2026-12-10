-- 01_comments.sql | PostgreSQL 18
-- Описания таблиц и колонок надстройки прогнозирования спроса.

COMMENT ON TABLE marts.daily_demand_features IS 'Витрина дневных признаков спроса по товарам для эконометрического моделирования и прогнозирования.';
COMMENT ON COLUMN marts.daily_demand_features.order_date IS 'Календарная дата начала обработки отправлений по МСК (полные дни).';
COMMENT ON COLUMN marts.daily_demand_features.product_id IS 'ID товара Ozon.';
COMMENT ON COLUMN marts.daily_demand_features.product_name IS 'Название товара из stg.products.';
COMMENT ON COLUMN marts.daily_demand_features.description_category_id IS 'ID категории описания товара из stg.products.';
COMMENT ON COLUMN marts.daily_demand_features.type_id IS 'ID типа товара из stg.products.';
COMMENT ON COLUMN marts.daily_demand_features.ordered_units IS 'Заказанные единицы товара за день (0 в дни без продаж).';
COMMENT ON COLUMN marts.daily_demand_features.delivered_units IS 'Доставленные единицы из заказов этого дня.';
COMMENT ON COLUMN marts.daily_demand_features.cancelled_units IS 'Отменённые единицы из заказов этого дня.';
COMMENT ON COLUMN marts.daily_demand_features.postings_count IS 'Число уникальных отправлений с товаром за день.';
COMMENT ON COLUMN marts.daily_demand_features.avg_unit_price IS 'Средневзвешенная цена заказанных единиц за день (NULL в дни без продаж).';
COMMENT ON COLUMN marts.daily_demand_features.last_known_price IS 'Последняя известная средневзвешенная цена товара на дату order_date.';
COMMENT ON COLUMN marts.daily_demand_features.fbo_share IS 'Доля FBO в заказанных единицах за день (NULL в дни без продаж).';
COMMENT ON COLUMN marts.daily_demand_features.last_known_fbo_share IS 'Последняя известная доля FBO товара на дату order_date.';
COMMENT ON COLUMN marts.daily_demand_features.day_of_week IS 'День недели по ISO (1 — понедельник, 7 — воскресенье).';
COMMENT ON COLUMN marts.daily_demand_features.is_weekend IS 'Признак выходного дня (суббота или воскресенье).';
COMMENT ON COLUMN marts.daily_demand_features.month_num IS 'Номер месяца (1–12).';
COMMENT ON COLUMN marts.daily_demand_features.lag_1d_units IS 'Заказанные единицы за предыдущий день (лаг 1 день).';
COMMENT ON COLUMN marts.daily_demand_features.lag_7d_units IS 'Заказанные единицы 7 дней назад (лаг 7 дней).';
COMMENT ON COLUMN marts.daily_demand_features.ma_7d_units IS 'Средние заказанные единицы за 7 предыдущих полных дней (без текущего дня).';
COMMENT ON COLUMN marts.daily_demand_features.ma_28d_units IS 'Средние заказанные единицы за 28 предыдущих полных дней (без текущего дня).';
COMMENT ON COLUMN marts.daily_demand_features.refreshed_at IS 'Время последнего пересчёта витрины.';
