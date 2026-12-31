#!/usr/bin/env bash
set -euo pipefail
: "${API_BASE_URL:?Set API_BASE_URL, e.g. https://my-api.azurewebsites.net}"
: "${FUNCTION_BASE_URL:?Set FUNCTION_BASE_URL, e.g. https://my-func.azurewebsites.net}"
for endpoint in /health/live /health/ready /api/operations; do
  echo "Checking ${API_BASE_URL}${endpoint}"
  curl --fail --show-error --silent "${API_BASE_URL}${endpoint}" | tee /dev/stderr >/dev/null
done
echo "Checking ${FUNCTION_BASE_URL}/api/health"
curl --fail --show-error --silent "${FUNCTION_BASE_URL}/api/health"
echo
echo "All smoke checks passed."
