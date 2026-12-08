import pytest
from fastapi.testclient import TestClient

from app.config import ConfigError, load_settings
from app.main import create_app
from app.security import check_password

GOOD_KEY = "x" * 40


@pytest.fixture
def client(tmp_path, monkeypatch):
    monkeypatch.setenv("SECRET_KEY", GOOD_KEY)
    monkeypatch.setenv("DB_URL", "sqlite://")
    monkeypatch.setenv("STORAGE_BACKEND", "local")
    monkeypatch.setenv("BUCKET", str(tmp_path / "uploads"))
    monkeypatch.setenv("APP_OWNER", "Zinulla Iassin (5483)")
    with TestClient(create_app()) as c:
        yield c


def test_health_and_ready(client):
    assert client.get("/healthz").json() == {"status": "ok"}
    r = client.get("/readyz")
    assert r.status_code == 200
    assert r.json()["checks"] == {"db": True, "storage": True}


def test_home_and_info_show_owner(client):
    assert "Zinulla Iassin (5483)" in client.get("/").text
    info = client.get("/info").json()
    assert info["owner"] == "Zinulla Iassin (5483)"
    assert info["domain"] == "bike-sharing"
    assert info["db_engine"] == "sqlite"


def test_items_crud(client):
    r = client.post("/api/items", json={"title": "Campus Cruiser #01", "description": "City bike"})
    assert r.status_code == 201
    item_id = r.json()["id"]
    assert client.get(f"/api/items/{item_id}").json()["title"] == "Campus Cruiser #01"
    r = client.put(f"/api/items/{item_id}", json={"title": "Campus Cruiser #01 v2"})
    assert r.json()["title"] == "Campus Cruiser #01 v2"
    assert len(client.get("/api/items").json()) == 1
    assert client.delete(f"/api/items/{item_id}").status_code == 204
    assert client.get(f"/api/items/{item_id}").status_code == 404


def test_bike_sharing_rent_and_return_flow(client):
    r = client.post(
        "/api/bikes",
        json={"title": "Trek FX 2 #07", "description": "Hybrid", "station": "Library Gate"},
    )
    assert r.status_code == 201
    bike = r.json()
    assert bike["status"] == "available"
    assert bike["station"] == "Library Gate"

    rented = client.post(f"/api/bikes/{bike['id']}/rent")
    assert rented.status_code == 200
    assert rented.json()["status"] == "rented"

    conflict = client.post(f"/api/bikes/{bike['id']}/rent")
    assert conflict.status_code == 409

    returned = client.post(f"/api/bikes/{bike['id']}/return?station=Dormitory%20A")
    assert returned.status_code == 200
    assert returned.json()["status"] == "available"
    assert returned.json()["station"] == "Dormitory A"


def test_attachment_roundtrip(client):
    item_id = client.post("/api/items", json={"title": "with file"}).json()["id"]
    r = client.post(f"/api/items/{item_id}/attachment", files={"file": ("a.txt", b"hello", "text/plain")})
    assert r.json()["attachment_name"] == "a.txt"
    assert client.get(f"/api/items/{item_id}/attachment").content == b"hello"


def test_metrics(client):
    client.post("/api/items", json={"title": "m"})
    body = client.get("/metrics").text
    assert "http_requests_total" in body
    assert "items_total 1.0" in body
    assert "db_up 1.0" in body


def test_password_checker(client):
    weak = client.post("/api/admin/check-password", json={"password": "password"}).json()
    assert weak["ok"] is False
    assert weak["rules"]["not_common"] is False

    # 14 chars with special symbol must fail with default min_length=15
    short_14 = client.post("/api/admin/check-password", json={"password": "Str0ng!Pass123"}).json()
    assert short_14["ok"] is False
    assert short_14["rules"]["min_length"] is False

    # 15+ chars without special symbol must fail
    no_symbol = client.post("/api/admin/check-password", json={"password": "Str0ngPassw0rd12"}).json()
    assert no_symbol["ok"] is False
    assert no_symbol["rules"]["has_symbol"] is False

    # 16 chars with special symbol passes
    valid_16 = client.post("/api/admin/check-password", json={"password": "Str0ng!Passw0rd#"}).json()
    assert valid_16["ok"] is True
    assert check_password("Short1!", min_length=15)["rules"]["min_length"] is False


def test_secret_key_required(monkeypatch):
    monkeypatch.setenv("DB_URL", "sqlite://")
    monkeypatch.setenv("SECRET_KEY", "too-short")
    with pytest.raises(ConfigError):
        load_settings()


def test_secrets_from_files(tmp_path, monkeypatch):
    (tmp_path / "key").write_text(GOOD_KEY + "\n")
    (tmp_path / "pw").write_text("p@ss/word")
    monkeypatch.delenv("SECRET_KEY", raising=False)
    monkeypatch.setenv("SECRET_KEY_FILE", str(tmp_path / "key"))
    monkeypatch.setenv("DB_PASSWORD_FILE", str(tmp_path / "pw"))
    monkeypatch.setenv("DB_URL", "mysql+pymysql://app_rw:${DB_PASSWORD}@mysql:3306/campus")
    s = load_settings()
    assert s.secret_key == GOOD_KEY
    assert s.db_url == "mysql+pymysql://app_rw:p%40ss%2Fword@mysql:3306/campus"
    assert s.db_engine == "mysql"
