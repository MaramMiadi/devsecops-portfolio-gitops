# Portfolio · état désiré

Argo CD suit main. Les overlays dev, staging et production ciblent trois namespaces distincts. Le tag bootstrap réserve la place du premier digest signé. Jenkins remplace ces deux références par environnement après validation. Le Job Prisma de vague 1 précède les applications de vague 2.

Prérequis et procédure dans [mini-cv](https://github.com/MaramMiadi/mini-cv/tree/act8). Chaque namespace possède ses propres Secrets db-credentials et harbor-read, créés hors Git. Le profil AppArmor portfolio-db est installé sur le nœud Ubuntu du laboratoire.

Pour vérifier le rendu avant une modification, exécuter `kubectl kustomize overlays/dev`.

## Q207 à Q215 — Synchronisation progressive sur K3s

Sur la VM, exporter KUBECONFIG vers le fichier du laboratoire. Installer au préalable Argo CD, Kyverno et la politique portfolio-signatures. Le Secret de lecture harbor-read doit exister dans les namespaces ciblés. Les digests DEV de la révision d2bc13a proviennent de la release v1.0.0. Cette release est signée par le workflow GitHub. La politique du laboratoire attend la clé publique locale. Il faut donc vérifier l'admission avant le déploiement.

```bash
export KUBECONFIG="$HOME/.kube/portfolio-lab"
bash lab/sync.sh check
# Après acceptation des deux images
bash lab/sync.sh dev
bash lab/sync.sh status
```

Le mode check soumet deux Pods en simulation côté serveur. Un refus interrompt la procédure avant toute création de Secret ou d'ApplicationSet. En cas de signature incompatible, vérifier la provenance et faire signer les digests approuvés par le processus de livraison. Conserver la politique en mode Enforce.

Le mode dev prépare le mot de passe PostgreSQL s'il manque, limite le générateur à DEV et attend Synced et Healthy sur la révision publiée. Relever le nombre de réplicas avant et après le changement Git, puis tester le self-healing avec le script de mini-cv. Pour Q210, conserver les deux révisions et les deux digests API distincts.

Pour le premier déploiement des autres environnements, préparer leurs namespaces et Secrets de lecture, puis promouvoir les deux digests dans Git. Utiliser le mode staging après DEV puis all après validation de k6 sur STAGING. Ces modes vérifient les digests des environnements ciblés avant de les ajouter. Le pipeline Jenkins gère les livraisons suivantes. Le mode status donne les révisions, les réplicas et les références déployées pour les captures. Aucun résultat de simulation ne vaut preuve de synchronisation.
