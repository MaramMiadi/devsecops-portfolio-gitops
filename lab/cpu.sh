#!/usr/bin/env bash
# One-time bootstrap when even Argo's migration hook cannot be scheduled.
set -euo pipefail
cd "$(dirname "$0")/.."
export KUBECONFIG="$HOME/.kube/portfolio-lab"
kubectl get node ubuntu-server
for pass in 1 2; do
  for env in dev staging production; do
    ns=gitops-$env
    pods=$(kubectl -n "$ns" get pods -l 'app in (api,frontend)' --field-selector=status.phase=Running -o json |
      jq -r '.items[] | select(.metadata.deletionTimestamp==null and
        .metadata.ownerReferences[0].kind=="ReplicaSet" and .spec.nodeName=="ubuntu-server" and
        (.spec.containers|length)==1 and .spec.containers[0].name==.metadata.labels.app and
        .spec.containers[0].resources.requests.cpu=="100m") |
        [.metadata.name,.spec.containers[0].name] | @tsv')
    while read -r pod app; do
      [[ -n $pod ]] || continue
      patch=$(jq -nc --arg app "$app" '{spec:{containers:[{name:$app,resources:{requests:{cpu:"25m"}}}]}}')
      kubectl -n "$ns" patch pod "$pod" --subresource=resize --type=strategic -p "$patch" || {
        # A concurrent rollout can remove the old Pod between list and patch.
        existing=$(kubectl -n "$ns" get pod "$pod" --ignore-not-found -o name)
        [[ -z $existing ]] || exit 1
      }
    done <<< "$pods"
  done
  sleep 5
done
kubectl describe node ubuntu-server | grep -A 6 'Allocated resources' || true
bash lab/sync.sh status
