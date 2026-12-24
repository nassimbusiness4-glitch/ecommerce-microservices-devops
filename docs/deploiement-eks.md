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
et accès possible par l'adresse IP brute. D'où le passage à un **Ingress** (étape 5).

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

## 5. Exposer l'application avec un Ingress (Application Load Balancer)

Le Service `frontendproxy` reste en `ClusterIP`. Une ressource Ingress décrit la règle d'entrée ; l'AWS Load Balancer Controller la lit
et crée un Application Load Balancer.

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: frontend-proxy
  annotations:
    alb.ingress.kubernetes.io/scheme: internet-facing   # ALB public
    alb.ingress.kubernetes.io/target-type: ip            # trafic envoyé directement aux IP des pods
spec:
  ingressClassName: alb                                  # traité uniquement par le controller ALB
  rules:
    - host: example.com                                  # routage par nom d'hôte
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: opentelemetry-demo-frontendproxy
                port:
                  number: 8080
```

```bash
kubectl apply -f ingress.yaml
kubectl get ingress        # ADDRESS : k8s-default-frontend-<id>.us-east-1.elb.amazonaws.com, port 80
```

- `target-type: ip` permet de garder le Service en `ClusterIP` (le mode `instance` nécessiterait un `NodePort`).
- Grâce à la règle `host`, l'ALB refuse les requêtes qui n'annoncent pas `example.com` : l'accès par l'IP ou par le nom technique de l'ALB renvoie une erreur 404.
- **Test sans domaine :** `example.com` n'étant pas un domaine possédé, la résolution est simulée sur le poste de test, dans le fichier `hosts`
  (`C:\Windows\System32\drivers\etc\hosts`) : `<IP de l'ALB>   example.com`, IP obtenue avec `nslookup` sur l'adresse de l'ALB.
  En production, on crée un enregistrement DNS (CNAME vers le nom de l'ALB) chez le fournisseur du domaine.

![Boutique servie via l'Ingress sur example.com](images/boutique-eks-ingress-example-com.png)

## 6. Nom de domaine réel avec Route 53

Le domaine `nassim-devops.xyz` est enregistré chez GoDaddy ; sa gestion DNS est déléguée à Amazon Route 53.

1. **Zone hébergée publique** `nassim-devops.xyz` dans Route 53 : AWS attribue 4 serveurs de noms (`ns-…awsdns-…`).
2. **Délégation** : chez le registrar (GoDaddy, *Serveurs de noms*), remplacement des serveurs par défaut par les 4 serveurs Route 53.
   Les enregistrements DNS restés chez GoDaddy ne sont alors plus utilisés.
3. **Enregistrement** `www`, type **A Alias**, cible : l'ALB créé par l'Ingress (un Alias suit le nom de l'ALB, dont les IP peuvent changer).
4. **Ingress** : `host: www.nassim-devops.xyz`, identique au nom de l'enregistrement DNS, puis `kubectl apply -f ingress.yaml`.

Vérifications :

```bash
nslookup -type=NS nassim-devops.xyz       # doit renvoyer les serveurs awsdns (délégation propagée)
nslookup www.nassim-devops.xyz            # doit renvoyer les IP de l'ALB
kubectl logs -n kube-system <pod aws-load-balancer-controller> | grep nassim-devops
                                          # règle ALB : host-header www.nassim-devops.xyz, path-pattern /*
```

Si le DNS n'est pas encore propagé (jusqu'à 48 h), la configuration peut être testée en forçant la résolution :
`curl --resolve www.nassim-devops.xyz:80:<IP de l'ALB> http://www.nassim-devops.xyz`.

Résultat : la boutique est accessible sur `http://www.nassim-devops.xyz`.
Évolution prévue : HTTPS avec un certificat ACM attaché à l'ALB (annotations de l'Ingress) et redirection HTTP vers HTTPS.

## 7. Nettoyage

Certaines ressources sont créées hors de Terraform (par Kubernetes ou par eksctl). Elles doivent être supprimées
**avant** `terraform destroy`, sinon le VPC reste utilisé et la destruction échoue.

1. `kubectl delete -f ingress.yaml` : le controller supprime l'ALB.
2. `kubectl delete -f complete-deploy.yaml` : supprime les Services (et un éventuel load balancer de Service).
3. `eksctl delete iamserviceaccount --cluster nassimops-eks --namespace kube-system --name aws-load-balancer-controller` : supprime le rôle IAM (pile CloudFormation).
4. `terraform destroy` depuis `eks/`.
5. Supprimer le fournisseur OIDC du cluster dans IAM (*Identity providers*).

6. Chez le registrar : rétablir les serveurs de noms par défaut ; dans Route 53 : supprimer l'enregistrement `www` puis la zone hébergée.

La policy IAM `AWSLoadBalancerControllerIAMPolicy` est conservée : elle est réutilisable et sans coût.
