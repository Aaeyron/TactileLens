# GUIDE: Automatic tests for keep alive transport. Run with: python -m unittest discover -s . -p "test_*.py" (in ai_service).
# TAGALOG: Awtomatikong test para sa keep alive transport. Tinitiyak na tama pa rin ang code.

"""KeepAliveTransport against a real local HTTP/1.1 server."""

import http.server
import socket
import threading
import unittest

from services.ocr.official_api_client import (
    KeepAliveTransport,
    OfficialApiClient,
    TransportError,
)


class _Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):  # noqa: N802
        self.server.requests.append(("GET", self.path, self.client_address[1], dict(self.headers)))
        if self.path == "/drop":
            # Close without an answer, as a stalled or reset connection.
            self.close_connection = True
            self.connection.close()
            return
        self._answer(b'{"ok": true}')

    def do_POST(self):  # noqa: N802
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length)
        self.server.requests.append(("POST", self.path, self.client_address[1], dict(self.headers)))
        self._answer(b"posted:" + body)

    def _answer(self, body: bytes) -> None:
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


def _closed_port() -> int:
    """A local port with nothing listening on it."""
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


class _Clock:
    def __init__(self):
        self.now = 0.0

    def __call__(self):
        return self.now


class KeepAliveTransportTests(unittest.TestCase):
    def setUp(self):
        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), _Handler)
        self.server.requests = []
        self.server.daemon_threads = True
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.base = f"http://127.0.0.1:{self.server.server_address[1]}"
        self.clock = _Clock()
        self.transport = KeepAliveTransport(clock=self.clock)

    def tearDown(self):
        self.transport.close()
        self.server.shutdown()
        self.server.server_close()

    def ports(self):
        return [port for _, _, port, _ in self.server.requests]

    def test_status_checks_share_one_connection(self):
        for _ in range(5):
            response = self.transport("GET", self.base + "/api/v2/ocr/jobs/job-1?x=1", {}, None, 5)
            self.assertEqual(response.status, 200)
            self.assertEqual(response.json(), {"ok": True})

        self.assertEqual(len(self.server.requests), 5)
        self.assertEqual(len(set(self.ports())), 1)
        self.assertEqual(self.server.requests[0][1], "/api/v2/ocr/jobs/job-1?x=1")

    def test_submits_always_use_a_new_connection(self):
        for _ in range(3):
            response = self.transport("POST", self.base + "/jobs", {"X-Test": "1"}, b"abc", 5)
            self.assertEqual(response.body, b"posted:abc")

        self.assertEqual(len(set(self.ports())), 3)
        self.assertEqual(self.server.requests[0][3].get("Connection"), "close")
        self.assertEqual(self.server.requests[0][3].get("X-Test"), "1")

    def test_a_submit_does_not_take_the_status_check_connection(self):
        self.transport("GET", self.base + "/a", {}, None, 5)
        self.transport("POST", self.base + "/jobs", {}, b"x", 5)
        self.transport("GET", self.base + "/b", {}, None, 5)

        get_ports = [port for method, _, port, _ in self.server.requests if method == "GET"]
        post_ports = [port for method, _, port, _ in self.server.requests if method == "POST"]
        self.assertEqual(get_ports[0], get_ports[1])
        self.assertNotIn(post_ports[0], get_ports)

    def test_an_idle_connection_is_not_kept_past_the_limit(self):
        self.transport("GET", self.base + "/a", {}, None, 5)
        self.clock.now += KeepAliveTransport.IDLE_SECONDS + 1
        self.transport("GET", self.base + "/b", {}, None, 5)

        self.assertEqual(len(set(self.ports())), 2)

    def test_a_dropped_connection_raises_and_the_next_request_uses_a_new_one(self):
        self.transport("GET", self.base + "/a", {}, None, 5)

        with self.assertRaises(TransportError):
            self.transport("GET", self.base + "/drop", {}, None, 5)

        response = self.transport("GET", self.base + "/c", {}, None, 5)
        self.assertEqual(response.status, 200)
        self.assertEqual(self.ports()[0], self.ports()[1])
        self.assertNotEqual(self.ports()[2], self.ports()[0])

    def test_no_server_raises_transport_error(self):
        with self.assertRaises(TransportError):
            self.transport("GET", f"http://127.0.0.1:{_closed_port()}/a", {}, None, 2)

    def test_unsupported_url_raises_transport_error(self):
        with self.assertRaises(TransportError):
            self.transport("GET", "ftp://example.invalid/a", {}, None, 2)

    def test_the_error_never_contains_header_values(self):
        with self.assertRaises(TransportError) as caught:
            self.transport(
                "GET",
                f"http://127.0.0.1:{_closed_port()}/a",
                {"Authorization": "bearer secret-123"},
                None,
                2,
            )

        self.assertNotIn("secret-123", str(caught.exception))


class EnvironmentUsesKeepAliveTests(unittest.TestCase):
    def test_the_deployed_client_keeps_connections_open(self):
        from unittest import mock

        with mock.patch.dict("os.environ", {"PADDLEOCR_ACCESS_TOKEN": "fake-token"}, clear=False):
            client = OfficialApiClient.from_environment()

        self.assertIsInstance(client._transport, KeepAliveTransport)


if __name__ == "__main__":
    unittest.main()
