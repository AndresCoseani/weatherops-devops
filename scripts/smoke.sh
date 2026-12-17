#!/usr/bin/env bash
set -euo pipefail

base_url=http://127.0.0.1:18080
health=$(curl --fail --silent --show-error --retry 15 --retry-all-errors \
  --retry-delay 4 --retry-max-time 100 --max-time 8 "$base_url/health")
jq -e '.status == "ok"' <<< "$health" > /dev/null
printf 'Ingress /health: %s\n' "$health"

weather=$(curl --fail --silent --show-error --max-time 8 "$base_url/weather?city=Cordoba")
jq -e '.city == "Cordoba" and .temperatureC == 24 and .source == "simulated"' \
  <<< "$weather" > /dev/null
printf 'Ingress /weather: %s\n' "$weather"

metrics_status=$(curl --silent --show-error --max-time 8 --output /dev/null \
  --write-out '%{http_code}' "$base_url/metrics")
if [[ "$metrics_status" != 404 ]]; then
  printf 'Expected Ingress /metrics to return 404, got %s\n' "$metrics_status" >&2
  exit 1
fi
printf 'Ingress /metrics: %s\n' "$metrics_status"

metrics=$(kubectl get --raw '/api/v1/namespaces/weatherops/services/http:weatherops:http/proxy/metrics')
grep -E '^http_requests_total\{.*route="/weather"' <<< "$metrics"
