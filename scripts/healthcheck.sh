#!/bin/bash
set -euo pipefail

url="${1:-http://localhost:8080}"

if ! command -v curl >/dev/null 2>&1; then
    echo "ERROR: curl is required but not installed" >&2
    exit 127
fi

rc=0
code=$(curl -s -o /dev/null -w '%{http_code}' \
    --connect-timeout 5 --max-time 10 "$url") || rc=$?

if [ "$rc" -ne 0 ]; then
    echo "FAIL: could not reach $url (curl exit code $rc)" >&2
    exit 2
fi

if [ "$code" -eq 200 ]; then
    echo "OK: $url returned HTTP $code"
    exit 0
fi

echo "FAIL: $url returned HTTP $code, expected 200" >&2
exit 1