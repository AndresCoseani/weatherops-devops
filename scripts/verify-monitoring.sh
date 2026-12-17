#!/usr/bin/env bash
set -euo pipefail

evidence_dir=$1
kubectl -n weatherops port-forward --address 127.0.0.1 service/prometheus 19090:9090 > "$evidence_dir/prometheus-forward.log" 2>&1 &
prometheus_pid=$!
kubectl -n weatherops port-forward --address 127.0.0.1 service/grafana 13000:3000 > "$evidence_dir/grafana-forward.log" 2>&1 &
grafana_pid=$!
trap 'kill "$prometheus_pid" "$grafana_pid" 2>/dev/null || true; wait "$prometheus_pid" "$grafana_pid" 2>/dev/null || true' EXIT

prometheus=http://127.0.0.1:19090
grafana=http://127.0.0.1:13000
curl --fail --silent --show-error --retry 10 --retry-all-errors --retry-delay 2 --max-time 5 "$prometheus/-/ready"
curl --fail --silent --show-error --retry 10 --retry-all-errors --retry-delay 2 --max-time 5 \
  "$grafana/api/dashboards/uid/weatherops" | jq -e '.dashboard.title == "WeatherOps" and (.dashboard.panels | length) == 4'

query='sum(http_requests_total{job="weatherops",route="/weather",status="200"})'
for attempt in {1..12}; do
  curl --fail --silent --show-error --max-time 5 'http://127.0.0.1:18080/weather?city=Cordoba' > /dev/null
  curl --fail --silent --show-error --max-time 5 --get --data-urlencode "query=$query" \
    "$grafana/api/datasources/proxy/uid/weatherops-prometheus/api/v1/query" > "$evidence_dir/weatherops-prometheus-query.json"
  if jq -e '.status == "success" and any(.data.result[]; (.value[1] | tonumber) > 0)' \
      "$evidence_dir/weatherops-prometheus-query.json" > /dev/null; then
    break
  fi
  if (( attempt == 12 )); then
    echo 'Grafana did not return a positive request count from Prometheus.' >&2
    exit 1
  fi
  sleep 5
done

curl --fail --silent --show-error --max-time 5 "$prometheus/api/v1/targets" |
  jq -e '[.data.activeTargets[] | select(.labels.job == "weatherops" and .health == "up") | {pod: .labels.pod, health}] | select(length > 0)' \
  | tee "$evidence_dir/weatherops-prometheus-targets.json"
google-chrome --headless --disable-dev-shm-usage --disable-gpu --window-size=1440,1000 \
  --virtual-time-budget=12000 --timeout=20000 --screenshot="$evidence_dir/weatherops-grafana.png" \
  "$grafana/d/weatherops/weatherops?orgId=1&from=now-10m&to=now&kiosk"
test -s "$evidence_dir/weatherops-grafana.png"
