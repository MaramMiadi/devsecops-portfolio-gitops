#!/usr/bin/env bash
# Q208: observe only. Never force a refresh, sync or rollout.
set -euo pipefail
cd "$(dirname "$0")/.."
export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/portfolio-lab}"
target=$(git rev-parse HEAD)
expected=$(awk '$2=="name:" {app=$3} app=="frontend" && $1=="count:" {print $2; exit}' overlays/dev/kustomization.yaml)
[[ $expected =~ ^[1-9][0-9]*$ ]]
printf 'Git %s | frontend attendu %s\n' "$target" "$expected"
for i in {1..60}; do
  app=$(kubectl -n argocd get application portfolio-dev -o json)
  dep=$(kubectl -n gitops-dev get deployment frontend -o json)
  printf '%s ' "$(date -u +%T)"
  jq -r '[.metadata.name,.status.sync.status,.status.health.status,.status.sync.revision] | join(" ")' <<<"$app"
  jq -r '"frontend prêt/désiré = \(.status.readyReplicas // 0)/\(.spec.replicas)"' <<<"$dep"
  if jq -e --arg rev "$target" '.status.sync.revision==$rev and .status.sync.status=="Synced" and .status.health.status=="Healthy"' <<<"$app" >/dev/null &&
     jq -e --argjson n "$expected" '.status.observedGeneration==.metadata.generation and .spec.replicas==$n and .status.readyReplicas==$n and .status.updatedReplicas==$n and .status.availableReplicas==$n and .status.replicas==$n' <<<"$dep" >/dev/null; then
    kubectl -n gitops-dev get deploy api db frontend
    exit 0
  fi
  sleep 6
done
echo "Révision ou réplicas non confirmés après six minutes" >&2
exit 1
