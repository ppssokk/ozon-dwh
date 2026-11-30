-- 01_comments.sql | PostgreSQL 18
-- Описания таблиц и колонок. Выполнять после 01_create_objects.sql.

COMMENT ON TABLE meta.load_runs
IS 'Журнал запусков загрузки: время выполнения, статус, количество полученных и записанных объектов, сведения об ошибке.';
COMMENT ON COLUMN meta.load_runs.load_run_id
IS 'Уникальный идентификатор запуска загрузки. Создаётся один раз и используется во всех записях этого запуска.';
COMMENT ON COLUMN meta.load_runs.started_at
IS 'Дата и время начала запуска загрузки.';
COMMENT ON COLUMN meta.load_runs.finished_at
IS 'Дата и время завершения запуска загрузки. NULL, пока запуск не завершён.';
COMMENT ON COLUMN meta.load_runs.status
IS 'Статус запуска: running — выполняется, success — успешно завершён, failed — завершён с ошибкой.';
COMMENT ON COLUMN meta.load_runs.received_count
IS 'Количество объектов, полученных из API в рамках запуска.';
COMMENT ON COLUMN meta.load_runs.written_count
IS 'Количество объектов, успешно записанных и зафиксированных в базе в рамках запуска.';
COMMENT ON COLUMN meta.load_runs.error_message
IS 'Описание ошибки загрузки. NULL, если ошибка не зафиксирована. Не должно содержать ключи API и пароли.';

COMMENT ON COLUMN raw.products.raw_id
IS 'Технический идентификатор строки. Генерируется PostgreSQL автоматически.';
COMMENT ON COLUMN raw.products.product_id
IS 'Идентификатор товара Ozon: поле id из ответа /v3/product/info/list. Повторы допускаются.';
COMMENT ON COLUMN raw.products.payload
IS 'Полный исходный JSON-объект одного товара, включая вложенные объекты и массивы.';
COMMENT ON COLUMN raw.products.loaded_at
IS 'Дата и время получения ответа API с данными товара.';
COMMENT ON COLUMN raw.products.load_run_id
IS 'Идентификатор запуска загрузки, в рамках которого получена запись. Ссылка на meta.load_runs.';
COMMENT ON TABLE raw.products
IS 'Исходные данные товаров Ozon. Каждая загрузка добавляет новые строки; сохраняются повторные состояния товаров без очистки исходного JSON.';

COMMENT ON TABLE raw.postings
IS 'Исходные данные отправлений Ozon по схемам FBO и FBS. Каждая загрузка добавляет новые строки с полным JSON; повторные состояния сохраняются.';
COMMENT ON COLUMN raw.postings.raw_id
IS 'Технический идентификатор строки. Генерируется PostgreSQL автоматически.';
COMMENT ON COLUMN raw.postings.scheme
IS 'Схема отгрузки: FBO — со склада Ozon, FBS — со склада продавца с доставкой Ozon.';
COMMENT ON COLUMN raw.postings.posting_number
IS 'Номер отправления Ozon. Повторы допускаются для сохранения состояний из разных загрузок.';
COMMENT ON COLUMN raw.postings.payload
IS 'Полный исходный JSON-объект отправления, включая вложенный список товарных позиций.';
COMMENT ON COLUMN raw.postings.loaded_at
IS 'Дата и время получения ответа API с данными отправления.';
COMMENT ON COLUMN raw.postings.load_run_id
IS 'Идентификатор запуска, в рамках которого получена запись. Ссылка на meta.load_runs.';

COMMENT ON TABLE stg.products
IS 'Актуальное подготовленное состояние каталога Ozon. Одна строка на товар. История исходных ответов хранится в raw.products.';
COMMENT ON COLUMN stg.products.product_id
IS 'Идентификатор товара Ozon. Источник: payload.id.';
COMMENT ON COLUMN stg.products.offer_id
IS 'Артикул продавца. Источник: payload.offer_id.';
COMMENT ON COLUMN stg.products.sku
IS 'Основной SKU из payload.sku. Дополнительные SKU хранятся в stg.product_sources.';
COMMENT ON COLUMN stg.products.name
IS 'Название товара. Источник: payload.name.';
COMMENT ON COLUMN stg.products.description_category_id
IS 'Идентификатор категории товара. Источник: payload.description_category_id.';
COMMENT ON COLUMN stg.products.type_id
IS 'Идентификатор типа товара. Источник: payload.type_id.';
COMMENT ON COLUMN stg.products.price
IS 'Текущая предельная цена товара без акций по определению API. Источник: payload.price. Для расчёта сумм покупок используется цена позиции отправления.';
COMMENT ON COLUMN stg.products.currency_code
IS 'Валюта цены каталога. Источник: payload.currency_code.';
COMMENT ON COLUMN stg.products.is_archived
IS 'Признак ручной архивации товара. Источник: payload.is_archived.';
COMMENT ON COLUMN stg.products.is_autoarchived
IS 'Признак автоматической архивации товара. Источник: payload.is_autoarchived.';
COMMENT ON COLUMN stg.products.product_status
IS 'Текущий статус товара. Источник: payload.statuses.status.';
COMMENT ON COLUMN stg.products.product_updated_at
IS 'Дата и время обновления товара в Ozon. Источник: payload.updated_at.';
COMMENT ON COLUMN stg.products.source_raw_id
IS 'Идентификатор выбранной исходной строки raw.products.raw_id.';
COMMENT ON COLUMN stg.products.source_loaded_at
IS 'Время получения исходных данных. Источник: raw.products.loaded_at.';
COMMENT ON COLUMN stg.products.load_run_id
IS 'Идентификатор выгрузки, принесшей исходные данные. Источник: raw.products.load_run_id.';

COMMENT ON TABLE stg.product_sources
IS 'Актуальные соответствия товаров и их SKU из payload.sources. Одна строка на элемент массива sources одного товара.';
COMMENT ON COLUMN stg.product_sources.product_id
IS 'Идентификатор товара Ozon, которому принадлежит элемент sources.';
COMMENT ON COLUMN stg.product_sources.source_position
IS 'Порядковый номер элемента в массиве payload.sources, начиная с 1. Может изменяться между выгрузками.';
COMMENT ON COLUMN stg.product_sources.sku
IS 'SKU товара из payload.sources[].sku. Уникальность в таблице не предполагается.';
COMMENT ON COLUMN stg.product_sources.source
IS 'Источник SKU из payload.sources[].source. Например, sds или fbo.';
COMMENT ON COLUMN stg.product_sources.source_raw_id
IS 'Идентификатор исходной строки raw.products.raw_id, из которой извлечён элемент sources.';
COMMENT ON COLUMN stg.product_sources.source_loaded_at
IS 'Время получения исходных данных. Источник: raw.products.loaded_at.';
COMMENT ON COLUMN stg.product_sources.load_run_id
IS 'Идентификатор выгрузки исходных данных. Источник: raw.products.load_run_id.';

COMMENT ON TABLE stg.postings
IS 'Актуальные подготовленные сведения об отправлениях Ozon. Одна строка на сочетание схемы работы и номера отправления.';
COMMENT ON COLUMN stg.postings.scheme
IS 'Схема работы: FBO или FBS. Источник: raw.postings.scheme.';
COMMENT ON COLUMN stg.postings.posting_number
IS 'Номер отправления. Источник: raw.postings.posting_number.';
COMMENT ON COLUMN stg.postings.order_id
IS 'Идентификатор заказа, к которому относится отправление. Источник: payload.order_id. Один заказ может содержать несколько отправлений.';
COMMENT ON COLUMN stg.postings.order_number
IS 'Номер заказа. Источник: payload.order_number.';
COMMENT ON COLUMN stg.postings.status
IS 'Основной статус отправления в исходном обозначении Ozon. Источник: payload.status.';
COMMENT ON COLUMN stg.postings.substatus
IS 'Уточняющий статус отправления в исходном обозначении Ozon. Источник: payload.substatus.';
COMMENT ON COLUMN stg.postings.created_at
IS 'Дата и время создания отправления, если поле доступно в ответе API. Источник: payload.created_at.';
COMMENT ON COLUMN stg.postings.processing_started_at
IS 'Дата и время начала обработки отправления. Источник: payload.in_process_at.';
COMMENT ON COLUMN stg.postings.delivering_at
IS 'Дата и время передачи отправления в доставку, если поле доступно. Источник: payload.delivering_date. Не является временем вручения покупателю.';
COMMENT ON COLUMN stg.postings.shipment_date
IS 'Рекомендованный срок отгрузки FBS. Источник: payload.shipment_date. Не является подтверждением фактической отгрузки.';
COMMENT ON COLUMN stg.postings.source_raw_id
IS 'Идентификатор выбранной исходной строки raw.postings.raw_id.';
COMMENT ON COLUMN stg.postings.source_loaded_at
IS 'Время получения исходных данных. Источник: raw.postings.loaded_at.';
COMMENT ON COLUMN stg.postings.load_run_id
IS 'Идентификатор выгрузки исходных данных. Источник: raw.postings.load_run_id.';

COMMENT ON TABLE stg.product_stocks
IS 'Актуальные остатки товаров Ozon. Одна строка на элемент массива payload.stocks.stocks одного товара.';
COMMENT ON COLUMN stg.product_stocks.product_id
IS 'Идентификатор товара Ozon, которому принадлежит запись об остатке.';
COMMENT ON COLUMN stg.product_stocks.stock_position
IS 'Порядковый номер элемента в массиве payload.stocks.stocks, начиная с 1. Может изменяться между выгрузками.';
COMMENT ON COLUMN stg.product_stocks.sku
IS 'SKU, к которому относится остаток. Источник: payload.stocks.stocks[].sku.';
COMMENT ON COLUMN stg.product_stocks.source
IS 'Источник остатка. Например, fbo или fbs. Источник: payload.stocks.stocks[].source.';
COMMENT ON COLUMN stg.product_stocks.present
IS 'Исходное значение present из payload.stocks.stocks[].present. Отсутствующее значение не заменяется нулём.';
COMMENT ON COLUMN stg.product_stocks.reserved
IS 'Исходное значение reserved из payload.stocks.stocks[].reserved. Отсутствующее значение не заменяется нулём.';
COMMENT ON COLUMN stg.product_stocks.source_raw_id
IS 'Идентификатор исходной строки raw.products.raw_id, из которой извлечён остаток.';
COMMENT ON COLUMN stg.product_stocks.source_loaded_at
IS 'Время получения исходных данных. Источник: raw.products.loaded_at.';
COMMENT ON COLUMN stg.product_stocks.load_run_id
IS 'Идентификатор выгрузки исходных данных. Источник: raw.products.load_run_id.';

COMMENT ON TABLE stg.posting_items
IS 'Актуальный состав отправлений Ozon. Одна строка на элемент массива payload.products выбранного состояния отправления.';
COMMENT ON COLUMN stg.posting_items.scheme
IS 'Схема работы: FBO или FBS. Источник: raw.postings.scheme.';
COMMENT ON COLUMN stg.posting_items.posting_number
IS 'Номер отправления, которому принадлежит позиция. Источник: raw.postings.posting_number.';
COMMENT ON COLUMN stg.posting_items.position_no
IS 'Порядковый номер элемента в массиве payload.products, начиная с 1. Может изменяться между выгрузками.';
COMMENT ON COLUMN stg.posting_items.sku
IS 'SKU позиции отправления. Источник: payload.products[].sku.';
COMMENT ON COLUMN stg.posting_items.offer_id
IS 'Артикул продавца, сохранённый в отправлении. Источник: payload.products[].offer_id.';
COMMENT ON COLUMN stg.posting_items.product_id
IS 'Идентификатор товара каталога, найденный по SKU через stg.product_sources. NULL, если однозначное соответствие не установлено.';
COMMENT ON COLUMN stg.posting_items.product_name
IS 'Название товара, сохранённое в отправлении. Источник: payload.products[].name.';
COMMENT ON COLUMN stg.posting_items.quantity
IS 'Количество единиц товара в позиции отправления. Источник: payload.products[].quantity.';
COMMENT ON COLUMN stg.posting_items.unit_price
IS 'Цена единицы товара из позиции отправления. Не заменяется текущей ценой каталога.';
COMMENT ON COLUMN stg.posting_items.currency_code
IS 'Валюта цены позиции отправления. При отсутствии в исходных данных не подставляется автоматически.';
COMMENT ON COLUMN stg.posting_items.source_raw_id
IS 'Идентификатор исходной строки raw.postings.raw_id, из которой извлечена позиция.';
COMMENT ON COLUMN stg.posting_items.source_loaded_at
IS 'Время получения исходных данных. Источник: raw.postings.loaded_at.';
COMMENT ON COLUMN stg.posting_items.load_run_id
IS 'Идентификатор выгрузки исходных данных. Источник: raw.postings.load_run_id.';

COMMENT ON TABLE marts.assortment_performance
IS 'Результативность ассортимента за выбранный период. Одна строка на период, схему работы, SKU и валюту. Период определяется по началу обработки отправления в Europe/Moscow, результат — по текущему статусу.';
COMMENT ON COLUMN marts.assortment_performance.period_start
IS 'Первый день анализируемого периода включительно.';
COMMENT ON COLUMN marts.assortment_performance.period_end
IS 'Последний день анализируемого периода включительно.';
COMMENT ON COLUMN marts.assortment_performance.scheme
IS 'Схема работы отправлений: FBO или FBS.';
COMMENT ON COLUMN marts.assortment_performance.sku
IS 'SKU, по которому рассчитаны показатели. Сохраняется даже при отсутствии соответствия каталогу.';
COMMENT ON COLUMN marts.assortment_performance.currency_code
IS 'Валюта денежных показателей. Разные валюты рассчитываются отдельно. NULL означает, что валюта неизвестна.';
COMMENT ON COLUMN marts.assortment_performance.product_id
IS 'Идентификатор сопоставленного товара из stg.products. NULL, если соответствие не установлено.';
COMMENT ON COLUMN marts.assortment_performance.offer_id
IS 'Артикул продавца для отображения в отчёте.';
COMMENT ON COLUMN marts.assortment_performance.product_name
IS 'Название товара для отображения в отчёте.';
COMMENT ON COLUMN marts.assortment_performance.postings_count
IS 'Количество различных отправлений с данным SKU в выбранном периоде и валюте.';
COMMENT ON COLUMN marts.assortment_performance.ordered_units
IS 'Суммарное количество единиц товара в позициях отправлений выбранного периода независимо от текущего статуса.';
COMMENT ON COLUMN marts.assortment_performance.delivered_units
IS 'Количество единиц товара в отправлениях, отнесённых к доставленным.';
COMMENT ON COLUMN marts.assortment_performance.cancelled_units
IS 'Количество единиц товара в отправлениях, отнесённых к отменённым.';
COMMENT ON COLUMN marts.assortment_performance.other_units
IS 'Количество единиц товара в остальных состояниях, включая незавершённые отправления.';
COMMENT ON COLUMN marts.assortment_performance.delivered_gross_amount
IS 'Сумма quantity * unit_price по доставленным позициям. Без вычета расходов и возвратов. Округляется до трёх знаков после запятой.';
COMMENT ON COLUMN marts.assortment_performance.previous_ordered_units
IS 'Количество единиц товара за предыдущий непосредственно примыкающий период той же длины, схемы, SKU и валюты.';
COMMENT ON COLUMN marts.assortment_performance.ordered_units_change_pct
IS 'Изменение ordered_units относительно previous_ordered_units в процентах. NULL при нулевой или неизвестной базе сравнения. Три знака после запятой.';
COMMENT ON COLUMN marts.assortment_performance.delivered_gross_share_pct
IS 'Доля SKU в общей стоимости доставленных позиций за тот же период, схему и валюту, в процентах. NULL, если знаменатель нулевой или неизвестен. Три знака после запятой.';
COMMENT ON COLUMN marts.assortment_performance.cancelled_units_share_pct
IS 'cancelled_units / (delivered_units + cancelled_units) * 100. NULL при нулевом или неизвестном знаменателе. Не является официальным показателем выкупа Ozon. Три знака после запятой.';
COMMENT ON COLUMN marts.assortment_performance.refreshed_at
IS 'Дата и время последнего пересчёта строки витрины.';

COMMENT ON TABLE marts.stock_overview
IS 'Текущие остатки и количество заказанных единиц за последние 28 полных дней. Одна строка на товар, SKU и схему работы. История состояний остатков не накапливается.';
COMMENT ON COLUMN marts.stock_overview.product_id
IS 'Идентификатор товара из stg.products.';
COMMENT ON COLUMN marts.stock_overview.sku
IS 'SKU из записи об остатках товара.';
COMMENT ON COLUMN marts.stock_overview.scheme
IS 'Схема работы: FBO или FBS. Определяется по источнику записи об остатках.';
COMMENT ON COLUMN marts.stock_overview.offer_id
IS 'Артикул продавца из текущего каталога.';
COMMENT ON COLUMN marts.stock_overview.product_name
IS 'Название товара из текущего каталога.';
COMMENT ON COLUMN marts.stock_overview.product_status
IS 'Текущий статус карточки товара из stg.products.product_status.';
COMMENT ON COLUMN marts.stock_overview.present
IS 'Значение present из данных Ozon об остатках. Резерв дополнительно не вычитается. NULL означает неизвестное значение.';
COMMENT ON COLUMN marts.stock_overview.reserved
IS 'Количество единиц в резерве по данным Ozon. NULL означает неизвестное значение.';
COMMENT ON COLUMN marts.stock_overview.ordered_units_28d
IS 'Количество заказанных единиц за указанный период по SKU и схеме работы. Суммируется по валютам из marts.assortment_performance независимо от текущего статуса отправления.';
COMMENT ON COLUMN marts.stock_overview.avg_daily_ordered_units
IS 'Среднее количество заказанных единиц за календарный день: ordered_units_28d / 28. Учитываются дни без заказов. Три знака после запятой.';
COMMENT ON COLUMN marts.stock_overview.period_start
IS 'Первый день периода заказов включительно, по московскому времени.';
COMMENT ON COLUMN marts.stock_overview.period_end
IS 'Последний день периода заказов включительно, по московскому времени.';
COMMENT ON COLUMN marts.stock_overview.stock_loaded_at
IS 'Дата и время загрузки исходной записи об остатках. Не является временем последнего изменения остатков в Ozon.';
COMMENT ON COLUMN marts.stock_overview.refreshed_at
IS 'Дата и время последнего пересчёта строки витрины.';

COMMENT ON TABLE marts.posting_control
IS 'Контроль последнего загруженного состояния отправлений FBO и FBS. Одна строка на схему работы и номер отправления. История состояний не накапливается.';
COMMENT ON COLUMN marts.posting_control.scheme
IS 'Схема работы отправления: FBO или FBS.';
COMMENT ON COLUMN marts.posting_control.posting_number
IS 'Номер отправления, полученный из Ozon API.';
COMMENT ON COLUMN marts.posting_control.order_id
IS 'Идентификатор заказа, к которому относится отправление.';
COMMENT ON COLUMN marts.posting_control.order_number
IS 'Номер заказа, к которому относится отправление.';
COMMENT ON COLUMN marts.posting_control.status
IS 'Последний загруженный статус отправления из stg.postings.';
COMMENT ON COLUMN marts.posting_control.substatus
IS 'Уточняющий статус отправления из stg.postings.';
COMMENT ON COLUMN marts.posting_control.processing_started_at
IS 'Дата и время начала обработки отправления.';
COMMENT ON COLUMN marts.posting_control.shipment_date
IS 'Рекомендуемая дата и время отгрузки FBS. Не является фактической датой передачи в доставку.';
COMMENT ON COLUMN marts.posting_control.delivering_at
IS 'Дата и время передачи FBS в доставку. Не является датой вручения покупателю.';
COMMENT ON COLUMN marts.posting_control.positions_count
IS 'Количество товарных позиций отправления из stg.posting_items. Не является количеством различных SKU.';
COMMENT ON COLUMN marts.posting_control.total_units
IS 'Суммарное количество единиц товара во всех позициях отправления.';
COMMENT ON COLUMN marts.posting_control.is_unfinished
IS 'FALSE для статусов delivered, cancelled и cancelled_from_split_pending; TRUE для остальных известных статусов. NULL, если статус отсутствует.';
COMMENT ON COLUMN marts.posting_control.unfinished_age_hours
IS 'Часы от начала обработки незавершённого отправления до пересчёта витрины. Не является временем нахождения в текущем статусе. NULL для завершённых отправлений, неизвестного статуса или отсутствующей даты начала обработки.';
COMMENT ON COLUMN marts.posting_control.handoff_duration_hours
IS 'Часы от начала обработки FBS до передачи в доставку. NULL для FBO или при отсутствии необходимых дат.';
COMMENT ON COLUMN marts.posting_control.is_waiting_past_shipment_date
IS 'TRUE, если незавершённое FBS ещё не передано в доставку и рекомендуемая дата отгрузки прошла. FALSE, если условие не выполнено. NULL для FBO или при недостатке данных для определения признака. Не является официальным показателем нарушения SLA Ozon.';
COMMENT ON COLUMN marts.posting_control.source_loaded_at
IS 'Дата и время загрузки исходного состояния отправления. Не является временем последнего изменения статуса в Ozon.';
COMMENT ON COLUMN marts.posting_control.refreshed_at
IS 'Дата и время последнего пересчёта строки витрины.';
