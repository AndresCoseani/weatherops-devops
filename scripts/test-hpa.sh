#!/usr/bin/env bash
set -euo pipefail

kubectl -n weatherops wait --for=condition=ScalingActive hpa/weatherops --timeout=180s
kubectl -n weatherops wait --for=jsonpath='{.status.replicas}'=1 deployment/weatherops --timeout=180s
kubectl -n weatherops wait --for=jsonpath='{.status.availableReplicas}'=1 deployment/weatherops --timeout=60s
echo 'Before load: 1 available replica'
kubectl -n weatherops get hpa

node scripts/load.mjs &
load_pid=$!
trap 'kill "$load_pid" 2>/dev/null || true; wait "$load_pid" 2>/dev/null || true' EXIT

scaled=false
for attempt in {1..26}; do
  available=$(kubectl -n weatherops get deployment weatherops -o json | jq -r '.status.availableReplicas // 0')
  if (( available >= 2 )); then
    printf 'During load: %s available replicas\n' "$available"
    kubectl -n weatherops get hpa
    kubectl -n weatherops top pods
    scaled=true
    break
  fi
  sleep 5
done
if [[ "$scaled" != true ]]; then
  echo 'HPA did not reach two available replicas during the load test.' >&2
  exit 1
fi

kill "$load_pid" 2>/dev/null || true
wait "$load_pid" 2>/dev/null || true
trap - EXIT
kubectl -n weatherops wait --for=jsonpath='{.spec.replicas}'=1 deployment/weatherops --timeout=240s
kubectl -n weatherops wait --for=jsonpath='{.status.replicas}'=1 deployment/weatherops --timeout=90s
kubectl -n weatherops wait --for=jsonpath='{.status.availableReplicas}'=1 deployment/weatherops --timeout=60s
echo 'After load: 1 available replica'
kubectl -n weatherops get hpa
