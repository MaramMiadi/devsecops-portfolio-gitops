#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/portfolio-lab}"
mode=${1:-check}
case "$mode" in check|dev|staging|all|status) ;; *) echo 'check | dev | staging | all | status'; exit 2 ;; esac
envs=(dev)
if [[ $mode == staging ]]; then envs+=(staging); fi
if [[ $mode == all || $mode == status ]]; then envs+=(staging production); fi
state(){
  kubectl -n argocd get applications -o custom-columns='NAME:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status,REV:.status.sync.revision'
  for e in "${envs[@]}"; do
    kubectl -n "gitops-$e" get deployments -o custom-columns='NAME:.metadata.name,READY:.status.readyReplicas,DESIRED:.spec.replicas,IMAGE:.spec.template.spec.containers[0].image'
  done
}
if [[ $mode == status ]]; then state; exit; fi
kubectl get node ubuntu-server
kubectl -n argocd rollout status deploy/argocd-applicationset-controller --timeout=60s
kubectl wait --for=condition=Ready clusterpolicy/portfolio-signatures --timeout=30s
rev=$(git rev-parse HEAD)
test -z "$(git status --porcelain -- base overlays lab)" || { echo 'Modifications locales non publiees'; exit 1; }
url=https://github.com/MaramMiadi/devsecops-portfolio-gitops.git
[[ $(git ls-remote "$url" refs/heads/main | cut -f1) == "$rev" ]] || { echo 'Mettre a jour main'; exit 1; }
declare -A expected
for e in "${envs[@]}"; do
  ns=gitops-$e
  kubectl -n "$ns" get secret harbor-read
  manifest=$(kubectl kustomize "overlays/$e")
  for app in api frontend; do
    repo=192.168.199.166:8443/portfolio/$app
    image=$(awk -v r="$repo@" '$1=="image:" && index($2,r)==1 {print $2}' <<<"$manifest" | sort -u)
    [[ $image == "$repo@"* && ${image#*@} =~ ^sha256:[a-f0-9]{64}$ ]] || { echo "$e/$app : digest absent ou ambigu"; exit 1; }
    expected[$e,$app]=$image
    if [[ $mode != check && $image != "${expected[dev,$app]}" ]]; then echo "Promotion incomplete pour $app"; exit 1; fi
    echo "$e $image"
    kubectl -n "$ns" run "check-$app" --restart=Never --image="$image" --dry-run=server \
      --overrides='{"spec":{"automountServiceAccountToken":false,"imagePullSecrets":[{"name":"harbor-read"}]}}'
  done
done
if [[ $mode == check ]]; then exit 0; fi
if [[ $mode != all ]]; then
  current=$(kubectl -n argocd get applicationset portfolio --ignore-not-found -o json)
  if [[ -n $current ]]; then
    jq -e --argjson n "${#envs[@]}" '[.spec.generators[].list.elements[].env] as $old | ($old - ["dev","staging"][:$n]) == []' <<<"$current" >/dev/null || { echo 'Refus de reduire un ApplicationSet existant'; exit 1; }
  fi
fi
for e in "${envs[@]}"; do
  ns=gitops-$e
  if [[ -z $(kubectl -n "$ns" get secret db-credentials --ignore-not-found -o name) ]]; then
    openssl rand -hex 24 | tr -d '\n' | kubectl -n "$ns" create secret generic db-credentials --from-file=password=/dev/stdin
  fi
done
if [[ $mode != all ]]; then
  kubectl create --dry-run=client -f lab/applications.yaml -o json | jq --argjson n "${#envs[@]}" '.spec.generators[0].list.elements |= .[:$n]' | kubectl apply -f -
else
  kubectl apply -f lab/applications.yaml
fi
for i in {1..80}; do
  data=$(kubectl -n argocd get applications -o json)
  if jq -e --arg rev "$rev" --argjson n "${#envs[@]}" '[.items[] | select(.metadata.name|test("^portfolio-(dev|staging|production)$"))] | length==$n and all(.[]; .status.sync.revision==$rev and .status.sync.status=="Synced" and .status.health.status=="Healthy")' <<<"$data" >/dev/null; then
    state
    for e in "${envs[@]}"; do
      for app in api frontend; do
        kubectl -n "gitops-$e" rollout status "deploy/$app" --timeout=120s
        [[ $(kubectl -n "gitops-$e" get deploy "$app" -o jsonpath='{.spec.template.spec.containers[0].image}') == "${expected[$e,$app]}" ]]
      done
    done
    exit 0
  fi
  if (( i % 6 == 1 )); then kubectl -n argocd get applications; fi
  sleep 6
done
state
kubectl -n argocd get applications -o json | jq '.items[] | {name:.metadata.name,conditions:.status.conditions,message:.status.operationState.message}'
exit 1
