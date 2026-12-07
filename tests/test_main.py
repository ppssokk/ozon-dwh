import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from main import choose_period, get_headers


def test_choose_period_regular_returns_56_days_utc():
    since, to = choose_period("regular")
    assert since.endswith("Z")
    assert to.endswith("Z")

    start = datetime.fromisoformat(since)
    end = datetime.fromisoformat(to)
    assert end - start == timedelta(days=56)


def test_choose_period_year_returns_364_days_utc():
    since, to = choose_period("year")
    start = datetime.fromisoformat(since)
    end = datetime.fromisoformat(to)
    assert end - start == timedelta(days=364)


def test_choose_period_custom_converts_timezone_to_utc():
    since, to = choose_period(
        "custom",
        since="2026-01-10T03:00:00+03:00",
        to="2026-01-15T06:30:00+03:00",
    )
    assert since == "2026-01-10T00:00:00Z"
    assert to == "2026-01-15T03:30:00Z"


@pytest.mark.parametrize("mode", ["regular", "year"])
def test_choose_period_rejects_dates_for_non_custom_modes(mode):
    with pytest.raises(ValueError, match="custom"):
        choose_period(mode, since="2026-01-01T00:00:00Z")


def test_choose_period_custom_requires_both_dates():
    with pytest.raises(ValueError):
        choose_period("custom", since="2026-01-01T00:00:00Z", to=None)


def test_choose_period_custom_rejects_invalid_iso():
    with pytest.raises(ValueError, match="ISO 8601"):
        choose_period("custom", since="01.01.2026", to="2026-01-10T00:00:00Z")


def test_choose_period_custom_rejects_naive_datetime():
    with pytest.raises(ValueError, match="часовой пояс"):
        choose_period("custom", since="2026-01-01T00:00:00", to="2026-01-10T00:00:00Z")


def test_choose_period_custom_rejects_future_end():
    future = (datetime.now(timezone.utc) + timedelta(days=2)).replace(microsecond=0)
    start = future - timedelta(days=5)
    with pytest.raises(ValueError, match="будущем"):
        choose_period("custom", since=start.isoformat(), to=future.isoformat())


def test_choose_period_custom_rejects_start_not_before_end():
    with pytest.raises(ValueError, match="раньше конца"):
        choose_period(
            "custom",
            since="2026-01-10T00:00:00Z",
            to="2026-01-10T00:00:00Z",
        )


def test_choose_period_custom_rejects_period_over_364_days():
    end = datetime.now(timezone.utc).replace(microsecond=0) - timedelta(days=1)
    start = end - timedelta(days=365)
    with pytest.raises(ValueError, match="364"):
        choose_period("custom", since=start.isoformat(), to=end.isoformat())


def test_choose_period_rejects_unknown_mode():
    with pytest.raises(ValueError):
        choose_period("monthly")


def test_get_headers_reads_seller_env(monkeypatch):
    monkeypatch.setenv("OZON_CLIENT_ID", " 12345 ")
    monkeypatch.setenv("OZON_API_KEY", " secret-1 ")
    monkeypatch.setenv("OZON_CLIENT_ID_2", "67890")
    monkeypatch.setenv("OZON_API_KEY_2", "secret-2")

    assert get_headers("seller_1") == {
        "Client-Id": "12345",
        "Api-Key": "secret-1",
        "Content-Type": "application/json",
    }
    assert get_headers("seller_2") == {
        "Client-Id": "67890",
        "Api-Key": "secret-2",
        "Content-Type": "application/json",
    }


def test_get_headers_raises_when_credentials_missing(monkeypatch):
    monkeypatch.delenv("OZON_CLIENT_ID", raising=False)
    monkeypatch.setenv("OZON_API_KEY", "secret-1")

    with pytest.raises(ValueError, match="seller_1"):
        get_headers("seller_1")


def test_get_headers_raises_for_unknown_seller():
    with pytest.raises(KeyError):
        get_headers("seller_99")
