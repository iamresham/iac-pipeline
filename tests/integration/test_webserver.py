"""
=============================================================================
Integration Tests - Web Server
Verifies: web server, SSL, response headers, health endpoint
=============================================================================
"""

import os
import ssl
import socket
import urllib.request
import urllib.error
import json
from datetime import datetime, timedelta

import pytest

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
ENV = os.environ.get("TEST_ENV", "dev")
TIMEOUT = 10

DOMAINS = {
    "dev": "app-dev.example.com",
    "staging": "app-staging.example.com",
    "prod": "app.example.com",
}

HOSTS = {
    "dev": {"web": "10.0.10.10", "mon": "10.0.10.30"},
    "staging": {"web": "10.1.10.10", "mon": "10.1.10.30"},
    "prod": {"web": "10.2.10.10", "mon": "10.2.10.30"},
}

DOMAIN = DOMAINS.get(ENV, DOMAINS["dev"])
HOSTS_ENV = HOSTS.get(ENV, HOSTS["dev"])


# ---------------------------------------------------------------------------
# Helper Functions
# ---------------------------------------------------------------------------
def make_request(url: str, allow_redirects: bool = False, timeout: int = TIMEOUT) -> urllib.request.Request:
    """Make an HTTP request and return the response."""
    req = urllib.request.Request(url)
    req.add_header("User-Agent", "IaC-Pipeline-Integration-Test/1.0")

    ctx = ssl.create_default_context()
    try:
        response = urllib.request.urlopen(req, timeout=timeout, context=ctx)
        return response
    except urllib.error.HTTPError as e:
        return e
    except urllib.error.URLError:
        return None


def get_ssl_expiry(hostname: str, port: int = 443) -> datetime:
    """Get SSL certificate expiration date."""
    ctx = ssl.create_default_context()
    with socket.create_connection((hostname, port), timeout=TIMEOUT) as sock:
        with ctx.wrap_socket(sock, server_hostname=hostname) as ssock:
            cert = ssock.getpeercert()
            not_after = cert["notAfter"]
            return datetime.strptime(not_after, "%b %d %H:%M:%S %Y %Z")


# ---------------------------------------------------------------------------
# Web Server Tests
# ---------------------------------------------------------------------------
class TestWebServer:
    """Tests for web server functionality."""

    def test_http_redirects_to_https(self):
        """Verify HTTP requests redirect to HTTPS (301)."""
        url = f"http://{DOMAIN}"
        req = urllib.request.Request(url)
        req.add_header("User-Agent", "IaC-Pipeline-Integration-Test/1.0")

        try:
            opener = urllib.request.build_opener(urllib.request.HTTPHandler)
            # Don't follow redirects
            opener.addheaders = [("User-Agent", "IaC-Pipeline-Integration-Test/1.0")]
            response = opener.open(req, timeout=TIMEOUT)
            # If we get here, it might have followed the redirect
            assert response.url.startswith("https://"), \
                f"Expected redirect to HTTPS, got: {response.url}"
        except urllib.error.HTTPError as e:
            assert e.code in (301, 302), \
                f"Expected 301/302 redirect, got {e.code}"
        except urllib.error.URLError:
            pytest.skip(f"Cannot connect to {url} (expected in CI without live infrastructure)")

    def test_https_responds_200(self):
        """Verify HTTPS endpoint returns 200 OK."""
        url = f"https://{DOMAIN}"
        response = make_request(url)

        if response is None:
            pytest.skip(f"Cannot connect to {url} (expected in CI without live infrastructure)")

        assert response.status == 200, \
            f"Expected 200, got {response.status}"

    def test_response_content_type(self):
        """Verify response has correct content type."""
        url = f"https://{DOMAIN}"
        response = make_request(url)

        if response is None:
            pytest.skip(f"Cannot connect to {url}")

        content_type = response.headers.get("Content-Type", "")
        assert "text/html" in content_type or "application/json" in content_type, \
            f"Unexpected content type: {content_type}"


# ---------------------------------------------------------------------------
# SSL/TLS Tests
# ---------------------------------------------------------------------------
class TestSSL:
    """Tests for SSL/TLS configuration."""

    def test_ssl_certificate_valid(self):
        """Verify SSL certificate is valid and not expired."""
        try:
            expiry = get_ssl_expiry(DOMAIN)
            assert expiry > datetime.utcnow(), \
                f"SSL certificate expired on {expiry}"
        except (socket.error, ssl.SSLError, OSError):
            pytest.skip(f"Cannot check SSL for {DOMAIN} (expected in CI)")

    def test_ssl_certificate_not_expiring_soon(self):
        """Verify SSL certificate has more than 30 days validity."""
        try:
            expiry = get_ssl_expiry(DOMAIN)
            min_expiry = datetime.utcnow() + timedelta(days=30)
            assert expiry > min_expiry, \
                f"SSL certificate expires within 30 days ({expiry})"
        except (socket.error, ssl.SSLError, OSError):
            pytest.skip(f"Cannot check SSL for {DOMAIN}")

    def test_tls_12_supported(self):
        """Verify TLS 1.2 is supported."""
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        ctx.minimum_version = ssl.TLSVersion.TLSv1_2
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE

        try:
            with socket.create_connection((DOMAIN, 443), timeout=TIMEOUT) as sock:
                with ctx.wrap_socket(sock, server_hostname=DOMAIN) as ssock:
                    assert ssock.version() in ("TLSv1.2", "TLSv1.3"), \
                        f"Unexpected TLS version: {ssock.version()}"
        except (socket.error, ssl.SSLError, OSError):
            pytest.skip(f"Cannot test TLS for {DOMAIN}")


# ---------------------------------------------------------------------------
# Security Headers Tests
# ---------------------------------------------------------------------------
class TestSecurityHeaders:
    """Tests for HTTP security headers."""

    @pytest.fixture(autouse=True)
    def setup(self):
        """Fetch response headers before each test."""
        self.response = make_request(f"https://{DOMAIN}")
        if self.response is None:
            pytest.skip(f"Cannot connect to {DOMAIN}")

    def test_x_frame_options(self):
        """Verify X-Frame-Options header is set."""
        header = self.response.headers.get("X-Frame-Options", "")
        assert header.upper() in ("DENY", "SAMEORIGIN"), \
            f"X-Frame-Options missing or invalid: {header}"

    def test_x_content_type_options(self):
        """Verify X-Content-Type-Options header is set."""
        header = self.response.headers.get("X-Content-Type-Options", "")
        assert header == "nosniff", \
            f"X-Content-Type-Options missing or invalid: {header}"

    def test_strict_transport_security(self):
        """Verify HSTS header is set."""
        header = self.response.headers.get("Strict-Transport-Security", "")
        assert "max-age=" in header, \
            f"Strict-Transport-Security missing: {header}"

    def test_server_header_no_version(self):
        """Verify server header doesn't expose version."""
        header = self.response.headers.get("Server", "")
        assert "nginx/" not in header.lower(), \
            f"Server header exposes version: {header}"


# ---------------------------------------------------------------------------
# Health Endpoint Tests
# ---------------------------------------------------------------------------
class TestHealthEndpoint:
    """Tests for the health check endpoint."""

    def test_health_endpoint_responds(self):
        """Verify /health endpoint returns 200."""
        url = f"https://{DOMAIN}/health"
        response = make_request(url)

        if response is None:
            pytest.skip(f"Cannot connect to {url}")

        assert response.status == 200, \
            f"Health endpoint returned {response.status}"

    def test_health_endpoint_returns_healthy(self):
        """Verify /health endpoint indicates healthy status."""
        url = f"https://{DOMAIN}/health"
        response = make_request(url)

        if response is None:
            pytest.skip(f"Cannot connect to {url}")

        try:
            body = json.loads(response.read().decode())
            assert body.get("status") in ("healthy", "ok", "UP"), \
                f"Health status not healthy: {body}"
        except json.JSONDecodeError:
            # Might be plain text
            body = response.read().decode()
            assert "healthy" in body.lower() or "ok" in body.lower(), \
                f"Health response not healthy: {body}"


# ---------------------------------------------------------------------------
# Monitoring Tests
# ---------------------------------------------------------------------------
class TestMonitoring:
    """Tests for monitoring agent availability."""

    def test_node_exporter_metrics(self):
        """Verify node exporter is serving metrics."""
        url = f"http://{HOSTS_ENV['mon']}:9100/metrics"
        try:
            response = urllib.request.urlopen(url, timeout=TIMEOUT)
            body = response.read().decode()
            assert "node_" in body, "Node exporter metrics not found"
        except urllib.error.URLError:
            pytest.skip(f"Cannot connect to node exporter at {url}")

    def test_prometheus_up(self):
        """Verify Prometheus is accessible."""
        url = f"http://{HOSTS_ENV['mon']}:9090/-/healthy"
        try:
            response = urllib.request.urlopen(url, timeout=TIMEOUT)
            assert response.status == 200, f"Prometheus health check returned {response.status}"
        except urllib.error.URLError:
            pytest.skip(f"Cannot connect to Prometheus at {url}")


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
