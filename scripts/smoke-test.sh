#!/usr/bin/env bash
# Smoke test - "is the NEW version really running and working?"
# Usage: bash scripts/smoke-test.sh <namespace> <expected-image-tag>
# Any failed check -> exit 1 -> the pipeline stops (prod is never deployed).

set -euo pipefail   # stop on the first error / unset variable / failed pipe

NAMESPACE="$1"
EXPECTED_VERSION="$2"
URL="http://localhost:8080"

# The Service is ClusterIP (not reachable from outside) -> tunnel it to localhost:8080
kubectl -n "$NAMESPACE" port-forward svc/api-app 8080:80 >/dev/null 2>&1 &
PF_PID=$!
trap 'kill $PF_PID 2>/dev/null || true' EXIT   # always close the tunnel at the end

# Wait until the tunnel answers (max ~20 s)
for i in $(seq 1 20); do
  curl -s "$URL/health" >/dev/null && break
  sleep 1
done

echo "1. GET /health must return 200"
curl -sf "$URL/health"
echo

echo "2. GET /version must be $EXPECTED_VERSION"
VERSION_JSON=$(curl -sf "$URL/version")
echo "$VERSION_JSON"
if ! echo "$VERSION_JSON" | grep -q "\"$EXPECTED_VERSION\""; then
  echo "FAIL: expected version $EXPECTED_VERSION - the old version is still running"
  exit 1
fi

echo "3. POST /api/tasks must create a task"
CREATED=$(curl -sf -X POST "$URL/api/tasks" \
  -H "content-type: application/json" \
  -d '{"title":"smoke test"}')
echo "$CREATED"
TASK_ID=$(echo "$CREATED" | sed -E 's/.*"id":"?([^",}]+)"?.*/\1/')

echo "4. GET /api/tasks/$TASK_ID must return it"
curl -sf "$URL/api/tasks/$TASK_ID"
echo

echo "Smoke test PASSED"
