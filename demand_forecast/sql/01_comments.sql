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

COMMENT ON TABLE meta.forecast_runs IS 'Журнал запусков обучения и расчёта эконометрической модели прогнозирования спроса.';
COMMENT ON COLUMN meta.forecast_runs.forecast_run_id IS 'UUID запуска расчёта прогноза.';
COMMENT ON COLUMN meta.forecast_runs.started_at IS 'Время старта расчёта прогноза.';
COMMENT ON COLUMN meta.forecast_runs.finished_at IS 'Время завершения расчёта прогноза.';
COMMENT ON COLUMN meta.forecast_runs.status IS 'Статус запуска: running, success или failed.';
COMMENT ON COLUMN meta.forecast_runs.model_name IS 'Название использованной спецификации эконометрической модели.';
COMMENT ON COLUMN meta.forecast_runs.train_start_date IS 'Начальная дата обучающей выборки.';
COMMENT ON COLUMN meta.forecast_runs.train_end_date IS 'Конечная дата обучающей выборки.';
COMMENT ON COLUMN meta.forecast_runs.horizon_weeks IS 'Горизонт прогноза в неделях (8 недель = 56 дней).';
COMMENT ON COLUMN meta.forecast_runs.products_count IS 'Количество активных товаров, для которых построен прогноз.';
COMMENT ON COLUMN meta.forecast_runs.r2 IS 'Коэффициент детерминации R^2 модели на обучающей выборке.';
COMMENT ON COLUMN meta.forecast_runs.adj_r2 IS 'Скорректированный коэффициент детерминации R^2_adj.';
COMMENT ON COLUMN meta.forecast_runs.test_mae IS 'Средняя абсолютная ошибка (MAE) на тестовом периоде.';
COMMENT ON COLUMN meta.forecast_runs.test_rmse IS 'Корень из средней квадратичной ошибки (RMSE) на тестовом периоде.';
COMMENT ON COLUMN meta.forecast_runs.test_mape IS 'Средняя абсолютная процентная ошибка (MAPE, %) на тестовом периоде.';
COMMENT ON COLUMN meta.forecast_runs.error_message IS 'Текст ошибки при статусе failed.';

COMMENT ON TABLE marts.demand_forecast IS 'Недельный прогноз спроса по активным товарам на горизонт 8 недель (56 дней) с 95% интервалами.';
COMMENT ON COLUMN marts.demand_forecast.product_id IS 'ID товара Ozon.';
COMMENT ON COLUMN marts.demand_forecast.forecast_week_start IS 'Дата начала прогнозируемой недели (понедельник по ISO).';
COMMENT ON COLUMN marts.demand_forecast.horizon_week IS 'Номер недели горизонта прогноза (от 1 до 8).';
COMMENT ON COLUMN marts.demand_forecast.predicted_units IS 'Точечный прогноз заказанных единиц за неделю.';
COMMENT ON COLUMN marts.demand_forecast.ci_lower IS 'Нижняя граница 95% доверительного интервала среднего спроса.';
COMMENT ON COLUMN marts.demand_forecast.ci_upper IS 'Верхняя граница 95% доверительного интервала среднего спроса.';
COMMENT ON COLUMN marts.demand_forecast.pi_lower IS 'Нижняя граница 95% прогнозного интервала.';
COMMENT ON COLUMN marts.demand_forecast.pi_upper IS 'Верхняя граница 95% прогнозного интервала.';
COMMENT ON COLUMN marts.demand_forecast.assumed_price IS 'Цена товара, использованная при расчёте прогноза.';
COMMENT ON COLUMN marts.demand_forecast.forecast_run_id IS 'Ссылка на запуск расчёта в meta.forecast_runs.';
COMMENT ON COLUMN marts.demand_forecast.refreshed_at IS 'Время записи прогноза в витрину.';
