# CI/CD du service Product Catalog (GitHub Actions + Argo CD)

Chaîne de livraison continue pour le microservice **product-catalog** (Go) :
une pull request déclenche la CI GitHub Actions, qui construit et publie l'image puis met à jour le manifeste Kubernetes dans Git ;
Argo CD détecte ce changement et déploie la nouvelle version sur le cluster EKS, sans commande manuelle (approche GitOps).

```
Pull request ──► GitHub Actions (CI) ──► Docker Hub : nassimops/product-catalog:<run_id>
                        │
                        └──► commit [CI] dans Git : kubernetes/productcatalog/deploy.yaml (nouveau tag)
                                                        │
                                                        ▼
                                              Argo CD (CD, GitOps) ──► EKS : nouveau ReplicaSet, nouveau pod
```

## 1. Intégration continue : `.github/workflows/ci.yaml`

Déclencheur : `pull_request` vers `main` (ouverture de la PR et chaque nouveau commit poussé dessus).
Chaque job s'exécute sur un runner GitHub `ubuntu-latest` distinct.

| Job | Dépend de | Étapes |
|---|---|---|
| `build` | — | checkout, Go 1.22, `go mod download`, `go build`, `go test ./...` |
| `code-quality` | — | checkout, Go 1.22, analyse statique avec golangci-lint |
| `docker` | `build` | checkout, Buildx, connexion à Docker Hub, build et push de `nassimops/product-catalog:<run_id>` |
| `updatek8s` | `docker` | checkout de la branche de la PR, remplacement de la ligne `image:` de `deploy.yaml` (`sed`), commit `[CI]` et push |

Choix de mise en œuvre :

- **Tag d'image = `github.run_id`** : identifiant unique par exécution, traçable de bout en bout (onglet Actions, Docker Hub, manifeste).
- **Aucun identifiant dans le dépôt** : `DOCKER_USERNAME` et `DOCKER_TOKEN` (Personal Access Token Docker Hub, droits Read & Write, avec expiration) sont des secrets du dépôt,
  créés avec `gh secret set`. Le push dans le dépôt utilise le `GITHUB_TOKEN` fourni automatiquement à chaque exécution.
- **Moindre privilège** : seul le job `updatek8s` reçoit `permissions: contents: write`.
- **Le commit `[CI]` est poussé sur la branche de la pull request** (`ref: ${{ github.head_ref }}`) et non directement sur `main` :
  la mise à jour du manifeste reste soumise à la revue et au merge de la PR.

## 2. Déploiement continu : Argo CD

Installation dans le cluster (namespace dédié) :

```bash
kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl get pods -n argocd                      # 7 pods Running
```

Accès à l'interface : Service `argocd-server` passé en `type: LoadBalancer` (`kubectl edit svc argocd-server -n argocd`).
Identifiant `admin` ; mot de passe initial dans le Secret `argocd-initial-admin-secret` (valeur encodée en base64).

Application Argo CD `product-catalog` :

| Paramètre | Valeur |
|---|---|
| Source | ce dépôt, dossier `kubernetes/productcatalog` (`deploy.yaml`, `svc.yaml`) |
| Destination | `https://kubernetes.default.svc` (cluster local), namespace `default` |
| Synchronisation | automatique, avec *Self Heal* (toute modification manuelle du cluster est annulée) |

Argo CD compare en continu l'état décrit dans Git à l'état du cluster (environ toutes les 3 minutes) et applique les écarts.

## 3. Validation de bout en bout

1. Image initiale du Deployment : `ghcr.io/open-telemetry/demo:1.12.0-productcatalogservice`.
2. Premier run de la CI : image `nassimops/product-catalog:51993478690`, même tag dans l'onglet Actions, sur Docker Hub et dans `deploy.yaml`.
   Création de l'Application Argo CD → synchronisation → le Deployment utilise `nassimops/product-catalog:51993478690`.
3. Modification du code poussée sur la PR → nouveau run → image `nassimops/product-catalog:52590324241` → commit `[CI]`
   → Argo CD synchronise automatiquement → nouveau ReplicaSet et nouveau pod, sans aucune commande sur le cluster.

```bash
kubectl describe deploy opentelemetry-demo-productcatalogservice | grep Image
#   Image:  nassimops/product-catalog:52590324241
kubectl get rs | grep productcatalog    # un ReplicaSet par version (historique utilisable pour un rollback)
```

![Application product-catalog synchronisée par Argo CD](images/argocd-application-product-catalog.png)

## 4. Points connus

- **Analyse statique en échec** : golangci-lint signale trois problèmes dans le code applicatif issu du projet OpenTelemetry Demo
  (fonction `createClient` inutilisée, `grpc.DialContext` dépréciée, `fmt.Sprintf` inutile). Le pipeline remplit son rôle en les détectant ;
  leur correction relève de l'équipe de développement. Le job `updatek8s` dépend volontairement du seul job `docker` dans ce lab ;
  en production, il dépendrait aussi de `code-quality` (`needs: [build, code-quality, docker]`) pour bloquer la mise à jour du manifeste.
- Avertissements non bloquants : dépréciation de Node.js 20 dans certaines actions, cache Go non restauré (`go.sum` hors de la racine du dépôt).

## 5. Nettoyage

Le load balancer d'Argo CD est créé hors de Terraform : il doit être supprimé avant `terraform destroy`.

```bash
kubectl delete namespace argocd          # supprime Argo CD et son load balancer
kubectl delete -f complete-deploy.yaml   # supprime l'application
terraform destroy                        # depuis eks/
```
