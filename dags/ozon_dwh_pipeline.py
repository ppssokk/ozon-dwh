"""Ручной запуск загрузки Ozon и обновления хранилища."""
from datetime import datetime, timedelta, timezone
from pathlib import Path

from airflow.sdk import Param, dag, get_current_context, task


@dag(
    dag_id="ozon_dwh_pipeline",
    start_date=datetime(2026, 1, 1, tzinfo=timezone.utc),
    schedule=None,
    catchup=False,
    max_active_runs=1,
    params={
        "seller": Param("seller_1", enum=["seller_1", "seller_2"], description="Выберите продавца"),
        "initialize": Param(False, type="boolean", description="Создать структуру при первом запуске и загрузить 364 дня"),
        "mode": Param("regular", enum=["regular", "year", "custom"]),
        "since": Param(None, type=["null", "string"]),
        "to": Param(None, type=["null", "string"]),
    },
    tags=["ozon", "dwh"],
)
def ozon_dwh_pipeline():
    @task
    def prepare_schema():
        # Инициализацию включаем явно при первом запуске.
        params = get_current_context()["params"]
        from main import get_headers, get_seller_settings
        get_headers(params["seller"])
        connection_id = get_seller_settings(params["seller"])["connection_id"]
        if not params["initialize"]:
            print("Инициализация не запрошена")
            return
        if params["mode"] == "custom" or params["since"] is not None or params["to"] is not None:
            raise ValueError("Для первой загрузки не задавайте свои даты: будет загружено 364 дня")
        from airflow.providers.postgres.hooks.postgres import PostgresHook

        sql_dir = Path("/opt/airflow/sql")
        tables = (
            "raw.products", "raw.postings", "meta.load_runs",
            "stg.products", "stg.product_sources", "stg.product_stocks",
            "stg.postings", "stg.posting_items",
            "marts.assortment_performance", "marts.stock_overview", "marts.posting_control",
        )
        hook = PostgresHook(postgres_conn_id=connection_id)
        connection = hook.get_conn()
        try:
            with connection.cursor() as cursor:
                present = []
                for table in tables:
                    cursor.execute("SELECT to_regclass(%s)", (table,))
                    if cursor.fetchone()[0] is not None:
                        present.append(table)
                if not present:
                    cursor.execute((sql_dir / "01_create_objects.sql").read_text(encoding="utf-8"))
                    print("Таблицы созданы")
                elif len(present) < len(tables):
                    missing = ", ".join(t for t in tables if t not in present)
                    raise RuntimeError(f"Найдена часть таблиц, отсутствуют: {missing}")

                comments_sql = (sql_dir / "01_comments.sql").read_text(encoding="utf-8")
                cursor.execute(comments_sql)
            connection.commit()
            print("Описания таблиц и колонок сохранены")
        except Exception:
            connection.rollback()
            raise
        finally:
            connection.close()

    @task(
        retries=2,
        retry_delay=timedelta(minutes=2),
        execution_timeout=timedelta(hours=2),
    )
    def load_raw():
        # main.py импортируем внутри задачи: он смонтирован только в контейнер scheduler.
        from main import main

        params = get_current_context()["params"]
        # Первая загрузка охватывает 364 дня.
        mode = "year" if params["initialize"] else params["mode"]
        main(mode=mode, since=params["since"], to=params["to"], seller=params["seller"])

    @task(
        retries=1,
        retry_delay=timedelta(minutes=1),
        execution_timeout=timedelta(minutes=30),
    )
    def execute_sql(filename):
        # Каждый SQL-файл содержит собственные BEGIN и COMMIT.
        from airflow.providers.postgres.hooks.postgres import PostgresHook

        sql = (Path("/opt/airflow/sql") / filename).read_text(encoding="utf-8")
        from main import get_seller_settings
        params = get_current_context()["params"]
        connection_id = get_seller_settings(params["seller"])["connection_id"]
        hook = PostgresHook(postgres_conn_id=connection_id)
        connection = hook.get_conn()
        try:
            connection.autocommit = True
            with connection.cursor() as cursor:
                cursor.execute(sql)
        finally:
            connection.close()
        print(f"Выполнен SQL-файл: {filename}")

    @task(
        retries=0,
        execution_timeout=timedelta(minutes=5),
    )
    def dq_checks():
        from airflow.providers.postgres.hooks.postgres import PostgresHook
        from main import get_seller_settings

        checks = (
            (
                "posting_control_row_count",
                """
                SELECT ABS(
                    (SELECT COUNT(*) FROM stg.postings)
                    - (SELECT COUNT(*) FROM marts.posting_control)
                )
                """,
            ),
            (
                "posting_control_items_present",
                """
                SELECT COUNT(*)
                FROM marts.posting_control
                WHERE positions_count IS NULL
                   OR positions_count <= 0
                   OR total_units IS NULL
                   OR total_units <= 0
                """,
            ),
            (
                "assortment_units_reconciliation",
                """
                WITH latest_period AS (
                    SELECT period_start, period_end
                    FROM marts.assortment_performance
                    ORDER BY period_end DESC, period_start DESC
                    LIMIT 1
                )
                SELECT ABS(
                    COALESCE((
                        SELECT SUM(a.ordered_units)
                        FROM marts.assortment_performance AS a
                        JOIN latest_period AS lp
                          ON a.period_start = lp.period_start
                         AND a.period_end = lp.period_end
                    ), 0)
                    - COALESCE((
                        SELECT SUM(i.quantity)
                        FROM stg.posting_items AS i
                        JOIN stg.postings AS p
                          ON p.scheme = i.scheme
                         AND p.posting_number = i.posting_number
                        JOIN latest_period AS lp ON TRUE
                        WHERE p.processing_started_at >= lp.period_start::TIMESTAMPTZ
                          AND p.processing_started_at < (lp.period_end + 1)::TIMESTAMPTZ
                    ), 0)
                )
                """,
            ),
            (
                "assortment_status_balance",
                """
                SELECT COUNT(*)
                FROM marts.assortment_performance
                WHERE delivered_units + cancelled_units + other_units <> ordered_units
                   OR ordered_units IS NULL
                   OR delivered_units IS NULL
                   OR cancelled_units IS NULL
                   OR other_units IS NULL
                """,
            ),
            (
                "stock_overview_period_sync",
                """
                SELECT COUNT(*)
                FROM marts.stock_overview AS s
                CROSS JOIN (
                    SELECT MAX(period_end) AS max_end
                    FROM marts.assortment_performance
                ) AS a
                WHERE a.max_end IS NOT NULL
                  AND s.period_end <> a.max_end
                """,
            ),
            (
                "stock_overview_present_reconciliation",
                """
                SELECT ABS(
                    COALESCE((
                        SELECT SUM(present)
                        FROM stg.product_stocks
                        WHERE UPPER(source) IN ('FBO', 'FBS')
                    ), 0)
                    - COALESCE((
                        SELECT SUM(present)
                        FROM marts.stock_overview
                    ), 0)
                )
                """,
            ),
        )

        params = get_current_context()["params"]
        connection_id = get_seller_settings(params["seller"])["connection_id"]
        hook = PostgresHook(postgres_conn_id=connection_id)
        connection = hook.get_conn()
        failed = []
        try:
            with connection.cursor() as cursor:
                cursor.execute("SET TIME ZONE 'Europe/Moscow'")
                for name, query in checks:
                    cursor.execute(query)
                    value = cursor.fetchone()[0]
                    status = "OK" if value == 0 else "FAIL"
                    print(f"[{status}] {name}: {value}")
                    if value != 0:
                        failed.append(f"{name}={value}")
        finally:
            connection.close()

        if failed:
            raise RuntimeError("Провалены проверки качества данных: " + ", ".join(failed))

    schema = prepare_schema()
    raw = load_raw()
    products = execute_sql.override(task_id="load_stg_products")("02_load_products.sql")
    postings = execute_sql.override(task_id="load_stg_postings")("03_load_postings.sql")
    assortment = execute_sql.override(task_id="load_assortment_performance")("04_load_assortment_performance.sql")
    stock = execute_sql.override(task_id="load_stock_overview")("05_load_stock_overview.sql")
    posting_control = execute_sql.override(task_id="load_posting_control")("06_load_posting_control.sql")
    dq = dq_checks()

    schema >> raw >> products >> postings >> assortment >> stock >> dq
    postings >> posting_control >> dq


ozon_dwh_pipeline()
