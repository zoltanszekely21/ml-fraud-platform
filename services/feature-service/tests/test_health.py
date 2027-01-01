from fastapi.testclient import TestClient
from feature_service.main import app

def test_healthz():
    client = TestClient(app)
    assert client.get("/healthz").status_code == 200
