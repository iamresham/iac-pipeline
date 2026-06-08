#!/bin/bash
# =============================================================================
# Post-Deployment Smoke Tests
# Verifies: SSH connectivity, HTTP response, HTTPS cert, monitoring agent
# =============================================================================
set -euo pipefail

# -----------------------------------------------------------------------------
# Configuration
# -----------------------------------------------------------------------------
ENV="${1:-dev}"
TIMEOUT=10
EXIT_CODE=0

# Color output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
NC='\033[0m'

# -----------------------------------------------------------------------------
# Helper functions
# -----------------------------------------------------------------------------
pass() { echo -e "  ${GREEN}[PASS]${NC} $1"; }
fail() { echo -e "  ${RED}[FAIL]${NC} $1"; EXIT_CODE=1; }
warn() { echo -e "  ${YELLOW}[WARN]${NC} $1"; }

check_ssh() {
    local host="$1"
    local port="${2:-22}"
    if timeout "$TIMEOUT" bash -c "echo > /dev/tcp/$host/$port" 2>/dev/null; then
        pass "SSH reachable on $host:$port"
    else
        fail "SSH unreachable on $host:$port"
    fi
}

check_http() {
    local url="$1"
    local expected_code="${2:-200}"
    local status
    status=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout "$TIMEOUT" "$url" 2>/dev/null || echo "000")
    if [ "$status" == "$expected_code" ]; then
        pass "HTTP $url returned $status"
    else
        fail "HTTP $url returned $status (expected $expected_code)"
    fi
}

check_https_cert() {
    local host="$1"
    local port="${2:-443}"
    local expiry
    expiry=$(echo | timeout "$TIMEOUT" openssl s_client -servername "$host" -connect "$host:$port" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)
    if [ -n "$expiry" ]; then
        local expiry_epoch
        expiry_epoch=$(date -d "$expiry" +%s 2>/dev/null || echo 0)
        local now_epoch
        now_epoch=$(date +%s)
        local days_left=$(( (expiry_epoch - now_epoch) / 86400 ))
        if [ "$days_left" -gt 30 ]; then
            pass "SSL cert for $host expires in $days_left days"
        elif [ "$days_left" -gt 0 ]; then
            warn "SSL cert for $host expires in $days_left days (renew soon)"
        else
            fail "SSL cert for $host has expired"
        fi
    else
        fail "Could not retrieve SSL certificate for $host:$port"
    fi
}

check_health_endpoint() {
    local url="$1"
    local response
    response=$(curl -s --connect-timeout "$TIMEOUT" "$url" 2>/dev/null || echo "")
    if echo "$response" | grep -q "healthy\|ok\|UP" 2>/dev/null; then
        pass "Health endpoint $url is healthy"
    else
        fail "Health endpoint $url is not healthy (response: $response)"
    fi
}

check_response_headers() {
    local url="$1"
    local headers
    headers=$(curl -sI --connect-timeout "$TIMEOUT" "$url" 2>/dev/null || echo "")

    # Check for security headers
    if echo "$headers" | grep -qi "x-frame-options" 2>/dev/null; then
        pass "X-Frame-Options header present"
    else
        warn "X-Frame-Options header missing"
    fi

    if echo "$headers" | grep -qi "x-content-type-options" 2>/dev/null; then
        pass "X-Content-Type-Options header present"
    else
        warn "X-Content-Type-Options header missing"
    fi

    if echo "$headers" | grep -qi "strict-transport-security" 2>/dev/null; then
        pass "Strict-Transport-Security header present"
    else
        warn "Strict-Transport-Security header missing"
    fi

    # Check server header is not exposing version
    if echo "$headers" | grep -qi "server: nginx/" 2>/dev/null; then
        warn "Server header exposes NGINX version"
    else
        pass "Server header does not expose version"
    fi
}

check_monitoring_agent() {
    local host="$1"
    local port="${2:-9100}"
    local response
    response=$(curl -s --connect-timeout "$TIMEOUT" "http://$host:$port/metrics" 2>/dev/null | head -5)
    if echo "$response" | grep -q "node_" 2>/dev/null; then
        pass "Node exporter metrics available on $host:$port"
    else
        fail "Node exporter metrics unavailable on $host:$port"
    fi
}

# -----------------------------------------------------------------------------
# Load environment-specific configuration
# -----------------------------------------------------------------------------
declare -A HOSTS
declare -A DOMAINS

case "$ENV" in
    dev)
        HOSTS=( [web]="10.0.10.10" [mon]="10.0.10.30" )
        DOMAINS=( [web]="app-dev.example.com" )
        ;;
    staging)
        HOSTS=( [web]="10.1.10.10" [mon]="10.1.10.30" )
        DOMAINS=( [web]="app-staging.example.com" )
        ;;
    prod)
        HOSTS=( [web]="10.2.10.10" [mon]="10.2.10.30" )
        DOMAINS=( [web]="app.example.com" )
        ;;
    *)
        echo "Unknown environment: $ENV"
        echo "Usage: $0 <dev|staging|prod>"
        exit 1
        ;;
esac

# -----------------------------------------------------------------------------
# Run smoke tests
# -----------------------------------------------------------------------------
echo ""
echo "========================================"
echo " Post-Deployment Smoke Tests: $ENV"
echo " $(date)"
echo "========================================"
echo ""

echo "--- SSH Connectivity ---"
check_ssh "${HOSTS[web]}" 22

echo ""
echo "--- HTTP/HTTPS Response ---"
check_http "http://${DOMAINS[web]}" "301"
check_http "https://${DOMAINS[web]}" "200"

echo ""
echo "--- SSL Certificate ---"
check_https_cert "${DOMAINS[web]}"

echo ""
echo "--- Health Endpoint ---"
check_health_endpoint "https://${DOMAINS[web]}/health"

echo ""
echo "--- Response Headers ---"
check_response_headers "https://${DOMAINS[web]}"

echo ""
echo "--- Monitoring Agent ---"
check_monitoring_agent "${HOSTS[mon]}" 9100

echo ""
echo "========================================"
if [ "$EXIT_CODE" -eq 0 ]; then
    echo -e " ${GREEN}ALL SMOKE TESTS PASSED${NC}"
else
    echo -e " ${RED}SOME SMOKE TESTS FAILED${NC}"
fi
echo "========================================"
echo ""

exit "$EXIT_CODE"
