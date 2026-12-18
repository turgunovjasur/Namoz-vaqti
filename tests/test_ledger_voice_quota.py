import importlib.util
import io
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

path = Path(__file__).resolve().parents[1] / "deploy/ledger-voice/server.py"
spec = importlib.util.spec_from_file_location("ledger_voice", path)
voice = importlib.util.module_from_spec(spec)
spec.loader.exec_module(voice)


def test_quota_is_atomic_and_uses_rolling_windows():
    now = 0
    quota = voice.VoiceQuota(clock=lambda: now)
    with ThreadPoolExecutor(max_workers=12) as pool:
        delays = list(pool.map(quota.reserve, ["one"] * 12))
    assert delays.count(0) == delays.count(60) == 6
    now = 59
    assert quota.reserve("one") == 1
    now = 60
    assert quota.reserve("one") == 0
    for client in range(193):
        assert quota.reserve(str(client)) == 0
    assert quota.reserve("new") == 86400 - 60
    now = 86400
    assert quota.reserve("new") == 0


def test_private_proxy_and_direct_client_addresses():
    assert voice.client_address("172.18.0.1", "1.1.1.1, 8.8.8.8") == "8.8.8.8"
    assert voice.client_address("8.8.8.8", "1.1.1.1") == "8.8.8.8"
    assert voice.client_address("172.18.0.1", "invalid") == "172.18.0.1"


def test_keyless_client_is_rate_limited_before_gemini():
    payload = b"test audio"
    request = (f"POST /draft HTTP/1.1\r\nContent-Type: audio/mp4\r\n"
               f"Content-Length: {len(payload)}\r\n\r\n").encode() + payload
    server = SimpleNamespace(quota=voice.VoiceQuota(clock=lambda: 0), api_key="fixture", model="fixture")
    with patch.object(voice, "analyze", return_value={"transcript": "Test", "items": []}) as analyze:
        for index in range(7):
            response = io.BytesIO()
            connection = SimpleNamespace(makefile=lambda *_: io.BytesIO(request), sendall=response.write,
                                         settimeout=lambda _: None)
            voice.Handler(connection, ("127.0.0.1", 123), server)
            assert response.getvalue().split()[1] == (b"200" if index < 6 else b"429")
        assert b"Retry-After: 60" in response.getvalue()
        assert analyze.call_count == 6
