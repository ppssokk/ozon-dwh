"""Расчёт прогноза спроса (M4 + Top-Down) и загрузка в marts.demand_forecast."""

import argparse
import os
from datetime import datetime, timezone
from pathlib import Path
from uuid import uuid4

import numpy as np
import pandas as pd
import psycopg
import statsmodels.api as sm

MODEL_NAME = "ols_adl_m4_top_down"
HORIZON_WEEKS = 8
TRAIN_WINDOW_WEEKS = 78
ACTIVE_LOOKBACK_DAYS = 180
MIN_ACTIVE_UNITS = 10
RECENT_SHARE_WEEKS = 8
EXOG_BASELINE_WEEKS = 4
M4_COLS = ["ln_lag1", "ln_active", "ln_price", "fbo_share"]

SELLERS = {
    "seller_1": "ozon_dwh",
    "seller_2": "ozon_dwh_seller2",
}


def load_env_file(env_path: Path) -> dict[str, str]:
    env: dict[str, str] = {}
    if not env_path.exists():
        return env
    for line in env_path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        env[key.strip()] = val.strip().strip('"').strip("'")
    return env


def get_db_config(seller: str | None = None, dbname: str | None = None) -> dict:
    """В Airflow берёт подключение из PostgresHook, локально — из env / .env."""
    if seller and not dbname:
        from airflow.providers.postgres.hooks.postgres import PostgresHook

        if seller not in SELLERS:
            raise ValueError(f"Неизвестный продавец: {seller}")
        conn_id = SELLERS[seller]
        conn = PostgresHook(postgres_conn_id=conn_id).get_connection(conn_id)
        return {
            "host": conn.host,
            "port": conn.port or 5432,
            "dbname": conn.schema,
            "user": conn.login,
            "password": conn.password,
            "connect_timeout": 10,
        }

    repo_root = Path(__file__).resolve().parent.parent
    env = load_env_file(repo_root / ".env")
    resolved_db = dbname or (
        SELLERS[seller] if seller in SELLERS else os.getenv("PGDATABASE", "ozon_dwh_seller2")
    )
    return {
        "host": os.getenv("PGHOST", "127.0.0.1"),
        "port": int(os.getenv("PGPORT", "5433")),
        "dbname": resolved_db,
        "user": os.getenv("PGUSER", "ozon_user"),
        "password": os.getenv("POSTGRES_PASSWORD", env.get("POSTGRES_PASSWORD", "")),
        "connect_timeout": 10,
    }


SQL_WEEKLY_STORE = """
WITH daily_store AS (
    SELECT
        order_date,
        SUM(ordered_units)::DOUBLE PRECISION AS ordered_units,
        (
            SUM(ordered_units * avg_unit_price)
            / NULLIF(SUM(ordered_units) FILTER (WHERE avg_unit_price IS NOT NULL), 0)
        )::DOUBLE PRECISION AS avg_price,
        (
            SUM(ordered_units * fbo_share)
            / NULLIF(SUM(ordered_units) FILTER (WHERE fbo_share IS NOT NULL), 0)
        )::DOUBLE PRECISION AS fbo_share,
        COUNT(DISTINCT product_id) FILTER (WHERE ordered_units > 0)::INTEGER AS active_products
    FROM marts.daily_demand_features
    GROUP BY order_date
)
SELECT
    DATE_TRUNC('week', order_date)::DATE AS week_start,
    SUM(ordered_units)::DOUBLE PRECISION AS ordered_units,
    (
        SUM(ordered_units * avg_price)
        / NULLIF(SUM(ordered_units) FILTER (WHERE avg_price IS NOT NULL), 0)
    )::DOUBLE PRECISION AS avg_price,
    (
        SUM(ordered_units * fbo_share)
        / NULLIF(SUM(ordered_units) FILTER (WHERE fbo_share IS NOT NULL), 0)
    )::DOUBLE PRECISION AS fbo_share,
    AVG(active_products)::DOUBLE PRECISION AS active_products
FROM daily_store
WHERE ordered_units > 0 AND avg_price IS NOT NULL AND fbo_share IS NOT NULL
GROUP BY DATE_TRUNC('week', order_date)::DATE
HAVING COUNT(*) = 7
ORDER BY week_start;
"""


SQL_ACTIVE_PRODUCT_SHARES = """
WITH bounds AS (
    SELECT %s::DATE AS last_full_week_end
), active_products AS (
    SELECT product_id
    FROM marts.daily_demand_features, bounds
    WHERE order_date > bounds.last_full_week_end - (%s::INTEGER)
      AND order_date <= bounds.last_full_week_end
    GROUP BY product_id
    HAVING SUM(ordered_units) >= %s
), recent_sales AS (
    SELECT
        f.product_id,
        SUM(f.ordered_units)::DOUBLE PRECISION AS recent_units
    FROM marts.daily_demand_features AS f
    JOIN active_products AS ap ON ap.product_id = f.product_id
    CROSS JOIN bounds
    WHERE f.order_date > bounds.last_full_week_end - (%s::INTEGER * 7)
      AND f.order_date <= bounds.last_full_week_end
    GROUP BY f.product_id
), latest_price AS (
    SELECT DISTINCT ON (f.product_id)
        f.product_id,
        f.last_known_price::DOUBLE PRECISION AS assumed_price
    FROM marts.daily_demand_features AS f
    JOIN active_products AS ap ON ap.product_id = f.product_id
    CROSS JOIN bounds
    WHERE f.order_date <= bounds.last_full_week_end
      AND f.last_known_price IS NOT NULL
    ORDER BY f.product_id, f.order_date DESC
)
SELECT
    ap.product_id,
    COALESCE(rs.recent_units, 0.0) AS recent_units,
    lp.assumed_price
FROM active_products AS ap
LEFT JOIN recent_sales AS rs ON rs.product_id = ap.product_id
LEFT JOIN latest_price AS lp ON lp.product_id = ap.product_id
ORDER BY ap.product_id;
"""


def load_training_data(conn: psycopg.Connection) -> tuple[pd.DataFrame, pd.DataFrame]:
    with conn.cursor() as cur:
        cur.execute(SQL_WEEKLY_STORE)
        weekly = pd.DataFrame(cur.fetchall(), columns=[d.name for d in cur.description])

    if len(weekly) < HORIZON_WEEKS + 20:
        raise ValueError(f"Недостаточно полных недель для обучения: {len(weekly)}")

    weekly["week_start"] = pd.to_datetime(weekly["week_start"])
    last_full_week_end = (weekly["week_start"].iloc[-1] + pd.Timedelta(days=6)).date()

    with conn.cursor() as cur:
        cur.execute(
            SQL_ACTIVE_PRODUCT_SHARES,
            (last_full_week_end, ACTIVE_LOOKBACK_DAYS, MIN_ACTIVE_UNITS, RECENT_SHARE_WEEKS),
        )
        products = pd.DataFrame(cur.fetchall(), columns=[d.name for d in cur.description])

    if products.empty or products["recent_units"].sum() <= 0:
        raise ValueError("Нет активных товаров с продажами за последнее окно долей")

    products["share"] = products["recent_units"] / products["recent_units"].sum()
    return weekly, products


def prepare_m4_features(weekly: pd.DataFrame) -> pd.DataFrame:
    df = weekly.sort_values("week_start").copy()
    df["ln_units"] = np.log(df["ordered_units"])
    df["ln_price"] = np.log(df["avg_price"])
    df["ln_active"] = np.log(df["active_products"])
    df["ln_lag1"] = df["ln_units"].shift(1)
    return df.dropna(subset=["ln_lag1"]).reset_index(drop=True)


def forecast_store_recursive(
    model: sm.regression.linear_model.RegressionResultsWrapper,
    history_df: pd.DataFrame,
    horizon_weeks: int = HORIZON_WEEKS,
) -> pd.DataFrame:
    """Рекурсивный прогноз магазина на horizon_weeks вперёд (факторы = среднее за последние 4 недели)."""
    bias_corr = float(np.exp(model.mse_resid / 2.0))
    base = history_df.tail(EXOG_BASELINE_WEEKS)
    base_ln_active = float(base["ln_active"].mean())
    base_ln_price = float(base["ln_price"].mean())
    base_fbo_share = float(base["fbo_share"].mean())

    last_ln_y = float(history_df["ln_units"].iloc[-1])
    last_week_start = history_df["week_start"].iloc[-1]

    rows = []
    for h in range(1, horizon_weeks + 1):
        x_row = pd.DataFrame([{
            "const": 1.0,
            "ln_lag1": last_ln_y,
            "ln_active": base_ln_active,
            "ln_price": base_ln_price,
            "fbo_share": base_fbo_share,
        }])
        sf = model.get_prediction(x_row).summary_frame(alpha=0.05).iloc[0]
        last_ln_y = float(sf["mean"])
        rows.append({
            "forecast_week_start": (last_week_start + pd.Timedelta(days=7 * h)).date(),
            "horizon_week": h,
            "predicted_units": float(np.exp(sf["mean"]) * bias_corr),
            "ci_lower": float(np.exp(sf["mean_ci_lower"]) * bias_corr),
            "ci_upper": float(np.exp(sf["mean_ci_upper"]) * bias_corr),
            "pi_lower": float(np.exp(sf["obs_ci_lower"]) * bias_corr),
            "pi_upper": float(np.exp(sf["obs_ci_upper"]) * bias_corr),
        })
    return pd.DataFrame(rows)


def fit_and_validate_m4(
    df_m4: pd.DataFrame,
) -> tuple[sm.regression.linear_model.RegressionResultsWrapper, dict]:
    # 1. Валидация на последних HORIZON_WEEKS неделях (честный боевой режим ex-ante)
    val_hist = df_m4.iloc[:-HORIZON_WEEKS]
    val_train = val_hist.tail(TRAIN_WINDOW_WEEKS)
    val_test = df_m4.iloc[-HORIZON_WEEKS:]

    val_model = sm.OLS(val_train["ln_units"], sm.add_constant(val_train[M4_COLS])).fit()
    val_pred_df = forecast_store_recursive(val_model, val_train, horizon_weeks=HORIZON_WEEKS)

    actual = val_test["ordered_units"].to_numpy(dtype=float)
    pred = val_pred_df["predicted_units"].to_numpy(dtype=float)
    test_mae = float(np.mean(np.abs(actual - pred)))
    test_rmse = float(np.sqrt(np.mean((actual - pred) ** 2)))
    test_mape = float(np.mean(np.abs((actual - pred) / actual)) * 100.0)

    # 2. Финальное обучение на свежем скользящем окне (до последней полной недели включительно)
    final_train = df_m4.tail(TRAIN_WINDOW_WEEKS)
    final_model = sm.OLS(final_train["ln_units"], sm.add_constant(final_train[M4_COLS])).fit()

    metrics = {
        "train_start_date": final_train["week_start"].iloc[0].date(),
        "train_end_date": (final_train["week_start"].iloc[-1] + pd.Timedelta(days=6)).date(),
        "r2": float(final_model.rsquared),
        "adj_r2": float(final_model.rsquared_adj),
        "test_mae": test_mae,
        "test_rmse": test_rmse,
        "test_mape": test_mape,
    }
    return final_model, metrics


def distribute_top_down(
    store_forecast: pd.DataFrame,
    products: pd.DataFrame,
    forecast_run_id,
    refreshed_at: datetime,
) -> list[tuple]:
    """Распределяет недельный прогноз магазина на активные товары по их долям."""
    rows: list[tuple] = []
    prod_records = [
        (
            int(r.product_id),
            float(r.share),
            None if pd.isna(r.assumed_price) else round(float(r.assumed_price), 3),
        )
        for r in products.itertuples(index=False)
    ]

    for w in store_forecast.itertuples(index=False):
        for product_id, share, assumed_price in prod_records:
            rows.append((
                product_id,
                w.forecast_week_start,
                int(w.horizon_week),
                round(w.predicted_units * share, 3),
                round(w.ci_lower * share, 3),
                round(w.ci_upper * share, 3),
                round(w.pi_lower * share, 3),
                round(w.pi_upper * share, 3),
                assumed_price,
                forecast_run_id,
                refreshed_at,
            ))
    return rows


def run_forecast(seller: str | None = "seller_2", dbname: str | None = None) -> dict:
    db_config = get_db_config(seller=seller, dbname=dbname)
    forecast_run_id = uuid4()

    with psycopg.connect(**db_config) as conn:
        # 1. Фиксируем старт запуска в meta.forecast_runs
        with conn.cursor() as cur:
            cur.execute(
                """
                INSERT INTO meta.forecast_runs (
                    forecast_run_id, started_at, status, model_name,
                    horizon_weeks, products_count
                )
                VALUES (%s, NOW(), 'running', %s, %s, 0);
                """,
                (forecast_run_id, MODEL_NAME, HORIZON_WEEKS),
            )
        conn.commit()

        try:
            # 2. Загружаем данные, валидируем и переобучаем M4 на свежих 78 неделях
            weekly, products = load_training_data(conn)
            df_m4 = prepare_m4_features(weekly)
            final_model, metrics = fit_and_validate_m4(df_m4)

            # 3. Прогноз на следующие 8 недель + Top-Down по активным товарам
            store_forecast = forecast_store_recursive(
                final_model, df_m4, horizon_weeks=HORIZON_WEEKS
            )
            refreshed_at = datetime.now(timezone.utc)
            forecast_rows = distribute_top_down(
                store_forecast, products, forecast_run_id, refreshed_at
            )

            # 4. В одной транзакции обновляем marts.demand_forecast и закрываем run как success
            with conn.cursor() as cur:
                cur.execute("LOCK TABLE marts.demand_forecast IN SHARE ROW EXCLUSIVE MODE;")
                cur.execute("DELETE FROM marts.demand_forecast;")
                cur.executemany(
                    """
                    INSERT INTO marts.demand_forecast (
                        product_id, forecast_week_start, horizon_week,
                        predicted_units, ci_lower, ci_upper, pi_lower, pi_upper,
                        assumed_price, forecast_run_id, refreshed_at
                    )
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s);
                    """,
                    forecast_rows,
                )
                cur.execute(
                    """
                    UPDATE meta.forecast_runs
                    SET finished_at = NOW(),
                        status = 'success',
                        train_start_date = %s,
                        train_end_date = %s,
                        products_count = %s,
                        r2 = %s,
                        adj_r2 = %s,
                        test_mae = %s,
                        test_rmse = %s,
                        test_mape = %s
                    WHERE forecast_run_id = %s;
                    """,
                    (
                        metrics["train_start_date"],
                        metrics["train_end_date"],
                        len(products),
                        round(metrics["r2"], 4),
                        round(metrics["adj_r2"], 4),
                        round(metrics["test_mae"], 3),
                        round(metrics["test_rmse"], 3),
                        round(metrics["test_mape"], 3),
                        forecast_run_id,
                    ),
                )
            conn.commit()
        except Exception as exc:
            conn.rollback()
            with conn.cursor() as cur:
                cur.execute(
                    """
                    UPDATE meta.forecast_runs
                    SET finished_at = NOW(),
                        status = 'failed',
                        error_message = %s
                    WHERE forecast_run_id = %s;
                    """,
                    (str(exc)[:2000], forecast_run_id),
                )
            conn.commit()
            raise

    summary = {
        "forecast_run_id": str(forecast_run_id),
        "products_count": len(products),
        "rows_written": len(forecast_rows),
        "store_forecast_56d": round(float(store_forecast["predicted_units"].sum()), 1),
        **metrics,
    }
    print(
        f"Прогноз готов: run={forecast_run_id}, товаров={len(products)}, строк={len(forecast_rows)}, "
        f"прогноз магазина на 56д={summary['store_forecast_56d']} шт., "
        f"R2={metrics['r2']:.3f}, test_MAPE={metrics['test_mape']:.1f}%"
    )
    return summary


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Прогноз спроса M4 + Top-Down")
    parser.add_argument("--seller", default="seller_2", choices=list(SELLERS.keys()))
    parser.add_argument(
        "--db",
        default=None,
        help="Имя БД для локального запуска (переопределяет --seller)",
    )
    args = parser.parse_args()
    run_forecast(seller=args.seller, dbname=args.db or SELLERS[args.seller])
