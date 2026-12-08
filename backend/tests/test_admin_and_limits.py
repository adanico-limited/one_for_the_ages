import asyncio

import pytest
from fastapi import HTTPException

from ofta_core.api.admin import verify_admin_key


def check(key):
    return asyncio.run(verify_admin_key(key))


def test_admin_is_off_when_no_key_is_configured(monkeypatch):
    monkeypatch.delenv("ADMIN_API_KEY", raising=False)
    with pytest.raises(HTTPException) as e:
        check("anything")
    assert e.value.status_code == 503


def test_admin_is_off_when_key_is_blank(monkeypatch):
    monkeypatch.setenv("ADMIN_API_KEY", "")
    with pytest.raises(HTTPException) as e:
        check("")
    assert e.value.status_code == 503


@pytest.mark.parametrize("sent", [None, "", "wrong", "right-ke"])
def test_admin_rejects_wrong_or_missing_key(monkeypatch, sent):
    monkeypatch.setenv("ADMIN_API_KEY", "right-key")
    with pytest.raises(HTTPException) as e:
        check(sent)
    assert e.value.status_code == 401


def test_admin_accepts_the_right_key(monkeypatch):
    monkeypatch.setenv("ADMIN_API_KEY", "right-key")
    assert check("right-key") is None
