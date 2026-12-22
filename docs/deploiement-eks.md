# Déploiement de l'application sur Amazon EKS

Cette procédure déploie les microservices de la boutique sur le cluster EKS créé avec Terraform ([eks/](../eks/)),
puis expose l'application sur Internet.

## Architecture

```
Internet ──► Load Balancer AWS (sous-réseaux publics)
                 │
                 ▼
          Service frontendproxy ──► pods (sous-réseaux privés, node group EKS)
                 │
                 ▼
          Services internes (ClusterIP) : cart, checkout, currency, payment, shipping…
```

- **Poste d'administration :** instance EC2 Ubuntu avec `kubectl`, AWS CLI v2, `eksctl` et Helm.
- **Identité AWS :** le même utilisateur IAM que pour Terraform. Le créateur du cluster en est administrateur par défaut.
- **Manifestes Kubernetes :** générés à partir du chart Helm officiel d'OpenTelemetry Demo (un Deployment et un Service par microservice).

## 1. Connecter kubectl au cluster

```bash
aws eks update-kubeconfig --name nassimops-eks --region us-east-1
kubectl config current-context   # doit pointer vers nassimops-eks
kubectl get nodes                # 2 nodes en état Ready
```

L'endpoint du cluster change à chaque recréation : cette commande est à relancer après chaque `terraform apply`.

## 2. Déployer les microservices

```bash
kubectl get all                                  # vérifier que le namespace est vide
kubectl apply -f serviceaccount.yaml             # identité commune aux pods de l'application
kubectl apply -f complete-deploy.yaml            # 19 Deployments, 17 Services, 1 ConfigMap
kubectl get pods                                 # attendre que tous les pods soient Running
```

Le Service Account est créé en premier : les Deployments y font référence (`serviceAccountName`) et leurs pods
ne peuvent pas démarrer s'il n'existe pas.

Points observés :

- `accounting` et `frauddetection` n'ont pas de Service : ils consomment des messages Kafka et ne sont appelés par aucun autre service.
- `accounting`, `checkout` et `frauddetection` restent quelques secondes en `Init:0/1` : un initContainer attend que Kafka soit disponible.
- Les microservices communiquent par le **nom DNS de leur Service**, transmis en variables d'environnement
  (par exemple `FLAGD_HOST=opentelemetry-demo-flagd`), jamais par adresse IP.

## 3. Exposer l'application (Service de type LoadBalancer)

Par défaut, tous les Services sont de type `ClusterIP` et ne sont joignables que depuis le cluster.
Pour un premier accès externe, le Service d'entrée `frontendproxy` passe en `LoadBalancer` :

```bash
kubectl edit svc opentelemetry-demo-frontendproxy    # type: ClusterIP → type: LoadBalancer
kubectl get svc opentelemetry-demo-frontendproxy     # EXTERNAL-IP : <nom>.us-east-1.elb.amazonaws.com
```

Le Cloud Controller Manager d'EKS crée un load balancer dans les sous-réseaux publics (tag `kubernetes.io/role/elb`).
L'application est accessible sur `http://<EXTERNAL-IP>:8080` après quelques minutes.

**Tests fonctionnels réalisés :** ajout au panier, changement de devise, calcul des frais de port, validation d'une commande.

| Panier | Commande validée |
|---|---|
| ![Panier](images/boutique-eks-loadbalancer-panier.png) | ![Commande](images/boutique-eks-commande-ok.png) |

**Limites de cette méthode :** configuration du load balancer hors de Kubernetes (HTTPS, règles), un load balancer facturé par Service exposé,
et accès possible par l'adresse IP brute. D'où le passage à un **Ingress** (étape suivante).

## 4. Installer l'AWS Load Balancer Controller (Ingress controller)

Le controller tourne en pod dans le cluster et crée des Application Load Balancers à partir des ressources Ingress.
Il obtient ses droits AWS par **IRSA** (IAM Roles for Service Accounts) : son Service Account Kubernetes est relié à un rôle IAM,
sans clé d'accès stockée dans le cluster.

```bash
export cluster_name=nassimops-eks

# Fournisseur OIDC : AWS fait confiance aux jetons émis par le cluster
eksctl utils associate-iam-oidc-provider --cluster $cluster_name --approve

# Policy IAM fournie par le projet du controller
curl -O https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v3.6.3/docs/install/iam_policy.json
aws iam create-policy --policy-name AWSLoadBalancerControllerIAMPolicy --policy-document file://iam_policy.json
# (si la policy existe déjà : aws iam create-policy-version ... --set-as-default)

# Rôle IAM + Service Account annoté avec ce rôle
eksctl create iamserviceaccount --cluster=$cluster_name --namespace=kube-system \
  --name=aws-load-balancer-controller --role-name AmazonEKSLoadBalancerControllerRole \
  --attach-policy-arn=arn:aws:iam::<ACCOUNT_ID>:policy/AWSLoadBalancerControllerIAMPolicy \
  --override-existing-serviceaccounts --region us-east-1 --approve

# Installation du controller avec Helm
helm repo add eks https://aws.github.io/eks-charts
helm repo update
helm install aws-load-balancer-controller eks/aws-load-balancer-controller -n kube-system \
  --set clusterName=$cluster_name \
  --set serviceAccount.create=false \
  --set serviceAccount.name=aws-load-balancer-controller \
  --set region=us-east-1 \
  --set vpcId=<VPC_ID>                  # output Terraform vpc_id

kubectl get pods -n kube-system         # 2 pods aws-load-balancer-controller en Running
```

## 5. Nettoyage

Certaines ressources sont créées hors de Terraform (par Kubernetes ou par eksctl). Elles doivent être supprimées
**avant** `terraform destroy`, sinon le VPC reste utilisé et la destruction échoue.

1. `kubectl delete -f complete-deploy.yaml` : supprime les Services, donc le load balancer créé par Kubernetes.
2. `eksctl delete iamserviceaccount --cluster nassimops-eks --namespace kube-system --name aws-load-balancer-controller` : supprime le rôle IAM (pile CloudFormation).
3. `terraform destroy` depuis `eks/`.
4. Supprimer le fournisseur OIDC du cluster dans IAM (*Identity providers*).

La policy IAM `AWSLoadBalancerControllerIAMPolicy` est conservée : elle est réutilisable et sans coût.
