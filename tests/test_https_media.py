from contextlib import contextmanager
from http.client import HTTPConnection
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from threading import Thread
from uuid import uuid4

from scripts.serve_media_https import MediaHandler, MediaServer


@contextmanager
def running(server):
    with server:
        thread = Thread(target=server.serve_forever)
        thread.start()
        try:
            yield server.server_port
        finally:
            server.shutdown()
            thread.join()


def test_media_rechecks_public_detail_before_serving(tmp_path):
    listing_id = uuid4()
    path = f"/media/{listing_id}/photo.jpg"
    photo = {"url": f"https://localhost:5443{path}"}
    detail = {"access": "public", "photos": [photo]}
    (tmp_path / "photo.jpg").write_bytes(b"test photo")

    class ListingAPI(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path != f"/v1/listings/{listing_id}":
                self.send_error(404)
                return
            self.send_response(200)
            self.end_headers()
            self.wfile.write(json.dumps(detail).encode())

    with running(ThreadingHTTPServer(("127.0.0.1", 0), ListingAPI)) as api_port:
        class TestMedia(MediaHandler):
            root = tmp_path

        TestMedia.api_port = api_port
        with running(MediaServer(("127.0.0.1", 0), TestMedia)) as port:
            client = HTTPConnection("127.0.0.1", port, timeout=3)
            try:
                for origin in ("http://localhost:3000", "http://127.0.0.1:3000"):
                    client.request("OPTIONS", path, headers={
                        "Origin": origin, "Access-Control-Request-Method": "GET",
                    })
                    response = client.getresponse()
                    assert response.status == 204
                    assert response.getheader("Access-Control-Allow-Origin") == origin
                    response.read()
                    client.request("GET", path, headers={"Origin": origin})
                    response = client.getresponse()
                    assert response.status == 200
                    assert response.getheader("Access-Control-Allow-Origin") == origin
                    assert response.getheader("Vary") == "Origin"
                    assert response.read() == b"test photo"
                client.request("HEAD", path, headers={"Origin": "https://example.org"})
                response = client.getresponse()
                assert response.getheader("Access-Control-Allow-Origin") is None
                response.read()
                detail["access"] = "locked"
                client.request("GET", path)
                response = client.getresponse()
                assert response.status == 404
                response.read()
                detail.update(access="public", photos=[])
                client.request("HEAD", path)
                assert client.getresponse().status == 404
            finally:
                client.close()
