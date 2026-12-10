"""Отдельный DAG прогнозирования спроса (M4 + Top-Down) поверх витрин DWH."""
from datetime import datetime, timedelta, timezone
from pathlib import Path

from airflow.sdk import Param, dag, get_current_context, task

FORECAST_SQL_DIR = Path("/opt/airflow/project/demand_forecast/sql")


@dag(
    dag_id="ozon_demand_forecast",
    start_date=datetime(2026, 1, 1, tzinfo=timezone.utc),
    # Ручной запуск (как у ozon_dwh_pipeline); для регулярного пересчёта по закрытым неделям: "0 4 * * 1".
    schedule=None,
    catchup=False,
    max_active_runs=1,
    params={
        "seller": Param("seller_2", enum=["seller_1", "seller_2"], description="Выберите продавца"),
    },
    tags=["ozon", "dwh", "forecast"],
)
def ozon_demand_forecast():
    @task(
        retries=0,
        execution_timeout=timedelta(minutes=5),
    )
    def prepare_forecast_schema():
        from airflow.providers.postgres.hooks.postgres import PostgresHook
        from main import get_seller_settings

        params = get_current_context()["params"]
        connection_id = get_seller_settings(params["seller"])["connection_id"]
        hook = PostgresHook(postgres_conn_id=connection_id)
        connection = hook.get_conn()
        try:
            with connection.cursor() as cursor:
                cursor.execute((FORECAST_SQL_DIR / "01_create_objects.sql").read_text(encoding="utf-8"))
                cursor.execute((FORECAST_SQL_DIR / "01_comments.sql").read_text(encoding="utf-8"))
            connection.commit()
            print("Таблицы и комментарии прогноза спроса готовы")
        except Exception:
            connection.rollback()
            raise
        finally:
            connection.close()

    @task(
        retries=1,
        retry_delay=timedelta(minutes=1),
        execution_timeout=timedelta(minutes=30),
    )
    def load_daily_demand_features():
        # SQL-файл содержит собственные BEGIN и COMMIT.
        from airflow.providers.postgres.hooks.postgres import PostgresHook
        from main import get_seller_settings

        params = get_current_context()["params"]
        connection_id = get_seller_settings(params["seller"])["connection_id"]
        sql = (FORECAST_SQL_DIR / "02_load_daily_demand_features.sql").read_text(encoding="utf-8")
        hook = PostgresHook(postgres_conn_id=connection_id)
        connection = hook.get_conn()
        try:
            connection.autocommit = True
            with connection.cursor() as cursor:
                cursor.execute(sql)
        finally:
            connection.close()
        print("Витрина marts.daily_demand_features обновлена")

    @task(
        retries=0,
        execution_timeout=timedelta(minutes=10),
    )
    def run_demand_forecast():
        from demand_forecast.forecast import run_forecast

        params = get_current_context()["params"]
        return run_forecast(seller=params["seller"])

    prepare_forecast_schema() >> load_daily_demand_features() >> run_demand_forecast()


ozon_demand_forecast()
