# Portfolio · état désiré

Argo CD suit main. Les overlays dev, staging et production ciblent trois namespaces distincts. Le tag bootstrap réserve la place du premier digest signé. Jenkins remplace ces deux références par environnement après validation. Le Job Prisma de vague 1 précède les applications de vague 2.

Prérequis et procédure dans [mini-cv](https://github.com/MaramMiadi/mini-cv/tree/act8). Chaque namespace possède ses propres Secrets db-credentials et harbor-read, créés hors Git. Le profil AppArmor portfolio-db est installé sur le nœud Ubuntu du laboratoire.

Pour vérifier le rendu avant une modification, exécuter `kubectl kustomize overlays/dev`.

## Q207 — Première synchronisation sur Ubuntu Server

Sur le nœud K3s `ubuntu-server`, Cosign a vérifié les signatures GitHub Actions de la release v1.0.0 avec `--new-bundle-format=true`. Les mêmes digests ont ensuite reçu une signature avec la clé du laboratoire au format attendu par Kyverno. Les entrées Rekor sont 4652091015 pour l’API et 4652096122 pour le frontend. Kyverno a admis les deux Pods de contrôle en simulation. Argo CD a ensuite déployé les applications et PostgreSQL.

À la [révision 9e8caf5](https://github.com/MaramMiadi/devsecops-portfolio-gitops/commit/9e8caf5), `portfolio-dev` est passé de `Synced / Progressing` à `Synced / Healthy`. Le frontend comptait deux réplicas prêts, l’API et PostgreSQL un chacun.

![Q207 et Q208 avant modification sur la VM Ubuntu](lab/q207-ubuntu.webp)

## Q208 — Observer la synchronisation automatique

Dans [la configuration DEV](overlays/dev/kustomization.yaml), la consigne du frontend passe de deux à un. Les images, l’API, STAGING et PRODUCTION restent inchangés. Depuis la VM, actualiser le clone puis observer la révision et les réplicas sans déclencher de synchronisation manuelle.

```bash
git pull --ff-only origin main
bash lab/observe-dev.sh
```

Le test attend la révision exacte du clone, les états Synced et Healthy et le nombre de réplicas disponibles prévu dans Git. La capture ci-dessus documente l’état initial.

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

### Q212 à Q215 — Réservations CPU sur la VM à deux cœurs

À la révision `08daa51`, quatre Pods de production restaient en attente avec `Insufficient cpu`. Les réservations atteignaient 2 000 mCPU pour 354 mCPU consommés au moment de la mesure. Les douze réplicas API et frontend des trois environnements auraient demandé 1 200 mCPU au total. Avec 25 mCPU par Pod, ils réservent désormais 300 mCPU. Cette valeur est propre au laboratoire et doit être réévaluée sous charge. La limite par conteneur reste à un cœur.

Si la saturation empêche le Job de migration de démarrer, lancer `bash lab/cpu.sh` sur la VM. Ce script demande le redimensionnement des Pods API et frontend actifs encore à 100 mCPU pour débloquer la réconciliation. Argo CD applique ensuite les modèles de Pods définis dans Git. Vérifier avec `bash lab/sync.sh status` que les trois applications sont synchronisées et saines, avec 1, 2 et 3 réplicas prêts respectivement. En cas d’échec, examiner les événements et les Jobs avant de relancer une synchronisation.
