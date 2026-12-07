import sys
from pathlib import Path
from unittest.mock import MagicMock, patch
from uuid import uuid4

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import ozon_functions as oz


def make_response(payload):
    response = MagicMock()
    response.raise_for_status.return_value = None
    response.json.return_value = payload
    return response


def test_get_product_list_paginates_until_total_items():
    pages = [
        make_response({
            "result": {
                "total_items": 3,
                "items": [{"product_id": 101}, {"product_id": 102}],
                "last_id": "cursor-1",
            }
        }),
        make_response({
            "result": {
                "total_items": 3,
                "items": [{"product_id": 103}],
                "last_id": "cursor-2",
            }
        }),
    ]

    with patch("ozon_functions.rq.post", side_effect=pages) as mock_post:
        result = oz.get_product_list("https://api.example", {"Client-Id": "1"})

    assert result == ["101", "102", "103"]
    assert mock_post.call_count == 2
    assert mock_post.call_args_list[0].kwargs["json"]["last_id"] == ""
    assert mock_post.call_args_list[1].kwargs["json"]["last_id"] == "cursor-1"


def test_get_product_list_handles_empty_catalog():
    empty_page = make_response({
        "result": {"total_items": 0, "items": [], "last_id": ""}
    })

    with patch("ozon_functions.rq.post", return_value=empty_page):
        assert oz.get_product_list("https://api.example", {}) == []


def test_get_product_details_splits_into_1000_item_batches():
    product_ids = [str(i) for i in range(1, 1002)]
    responses = [
        make_response({"items": [{"id": i} for i in range(1, 1001)]}),
        make_response({"items": [{"id": 1001}]}),
    ]

    with patch("ozon_functions.rq.post", side_effect=responses) as mock_post:
        final_data, load_run_id = oz.get_product_details(product_ids, "https://api.example", {})

    assert mock_post.call_count == 2
    assert len(mock_post.call_args_list[0].kwargs["json"]["product_id"]) == 1000
    assert len(mock_post.call_args_list[1].kwargs["json"]["product_id"]) == 1
    assert len(final_data) == 1001
    assert {row["load_run_id"] for row in final_data} == {load_run_id}


@pytest.mark.parametrize(
    ("func", "expected_scheme", "expected_path"),
    [
        (oz.get_fbo_postings, "FBO", "/v3/posting/fbo/list"),
        (oz.get_fbs_postings, "FBS", "/v4/posting/fbs/list"),
    ],
)
def test_get_postings_paginates_cursor(func, expected_scheme, expected_path):
    run_id = uuid4()
    responses = [
        make_response({
            "postings": [{"posting_number": "111-001"}],
            "has_next": True,
            "cursor": "next-page",
        }),
        make_response({
            "postings": [{"posting_number": "111-002"}],
            "has_next": False,
            "cursor": "",
        }),
    ]

    with patch("ozon_functions.rq.post", side_effect=responses) as mock_post:
        rows = func(
            "https://api.example",
            {},
            "2026-01-01T00:00:00Z",
            "2026-01-10T00:00:00Z",
            run_id,
        )

    assert len(rows) == 2
    assert [row["posting_number"] for row in rows] == ["111-001", "111-002"]
    assert {row["scheme"] for row in rows} == {expected_scheme}
    assert {row["load_run_id"] for row in rows} == {run_id}
    assert mock_post.call_args_list[0].args[0].endswith(expected_path)
    assert mock_post.call_args_list[1].kwargs["json"]["cursor"] == "next-page"


@pytest.mark.parametrize("func", [oz.get_fbo_postings, oz.get_fbs_postings])
def test_get_postings_fails_on_empty_cursor_when_has_next(func):
    response = make_response({
        "postings": [{"posting_number": "111-001"}],
        "has_next": True,
        "cursor": "",
    })

    with patch("ozon_functions.rq.post", return_value=response):
        with pytest.raises(ValueError, match="курсор"):
            func("https://api.example", {}, "2026-01-01T00:00:00Z", "2026-01-10T00:00:00Z", uuid4())


@pytest.mark.parametrize("func", [oz.get_fbo_postings, oz.get_fbs_postings])
def test_get_postings_fails_on_repeating_cursor(func):
    responses = [
        make_response({
            "postings": [{"posting_number": "111-001"}],
            "has_next": True,
            "cursor": "same-cursor",
        }),
        make_response({
            "postings": [{"posting_number": "111-002"}],
            "has_next": True,
            "cursor": "same-cursor",
        }),
    ]

    with patch("ozon_functions.rq.post", side_effect=responses):
        with pytest.raises(ValueError, match="повторяется"):
            func("https://api.example", {}, "2026-01-01T00:00:00Z", "2026-01-10T00:00:00Z", uuid4())


@pytest.mark.parametrize("func", [oz.get_fbo_postings, oz.get_fbs_postings])
def test_get_postings_fails_on_unexpected_payload_types(func):
    response = make_response({"postings": {}, "has_next": "false"})

    with patch("ozon_functions.rq.post", return_value=response):
        with pytest.raises(ValueError, match="postings/has_next"):
            func("https://api.example", {}, "2026-01-01T00:00:00Z", "2026-01-10T00:00:00Z", uuid4())


def test_load_products_rejects_mismatched_run_id():
    rows = [{"load_run_id": uuid4()}]
    with pytest.raises(ValueError, match="другого запуска"):
        oz.load_products(rows, uuid4(), db_config={})


def test_load_postings_rejects_mismatched_scheme_or_run_id():
    run_id = uuid4()
    bad_scheme_rows = [{"load_run_id": run_id, "scheme": "FBS"}]
    with pytest.raises(ValueError, match="другой схеме"):
        oz.load_postings(bad_scheme_rows, [], run_id, db_config={})

    bad_run_rows = [{"load_run_id": uuid4(), "scheme": "FBS"}]
    with pytest.raises(ValueError, match="другой схеме"):
        oz.load_postings([], bad_run_rows, run_id, db_config={})
