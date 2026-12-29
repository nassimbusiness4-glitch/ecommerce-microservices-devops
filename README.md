# E-commerce microservices – projet DevOps

Projet personnel de mise en pratique DevOps sur une application e-commerce réaliste,
composée d'une quinzaine de microservices écrits dans différents langages.

## L'application

Boutique en ligne de démonstration (produits d'astronomie) issue du projet open source
[OpenTelemetry Demo](https://opentelemetry.io/docs/demo/).
Le code de l'application n'est pas le mien : mon travail porte sur tout ce qui permet de la faire tourner.

Schéma des services et de leurs liens : [docs/architecture.md](docs/architecture.md)

## Architecture

```
Développeur ──► Pull request GitHub
                     │
                     ▼
        GitHub Actions (CI) : build, tests, analyse statique, image Docker
                     │                         │
                     ▼                         ▼
     Docker Hub (image versionnée)    Git : manifeste Kubernetes mis à jour
                                               │
                                               ▼
                                   Argo CD (CD, GitOps)
                                               │
                                               ▼
   Amazon EKS (VPC 3 zones, Terraform) ──► Ingress / ALB ──► www.nassim-devops.xyz (Route 53)
```

## Ce que j'ai mis en place

| Domaine | Réalisation | Détail |
|---|---|---|
| Conteneurisation | Dockerfiles de services Go, Java et Python, dont un multi-stage | [Product Catalog](services/product-catalog/) · [Ad](services/ad/) · [Recommendation](services/recommendation/) |
| Infrastructure as Code | Terraform en modules : VPC sur 3 zones (sous-réseaux publics et privés, NAT Gateway), cluster EKS avec node group, state distant dans S3 avec verrou natif | [eks/](eks/) · [backend](eks/backend/) |
| Kubernetes sur EKS | Déploiement des microservices, AWS Load Balancer Controller (IRSA), Ingress avec Application Load Balancer | [procédure](docs/deploiement-eks.md) |
| DNS | Délégation du domaine à Route 53, enregistrement A Alias vers l'ALB | [procédure](docs/deploiement-eks.md#6-nom-de-domaine-réel-avec-route-53) |
| CI/CD | GitHub Actions (build, tests, analyse statique, image, mise à jour du manifeste) et déploiement GitOps avec Argo CD, validé de bout en bout | [procédure](docs/ci-cd.md) |

L'environnement AWS est un environnement de démonstration : il est recréé avec Terraform pour chaque session de travail,
puis détruit, afin de maîtriser les coûts.

## Sécurité

- Aucun identifiant dans le dépôt : secrets GitHub pour la CI, Personal Access Token Docker Hub à durée limitée, state Terraform exclu de Git.
- Moindre privilège : rôle IAM dédié au controller ALB via IRSA ; droit d'écriture accordé au seul job CI qui en a besoin.
- Nœuds Kubernetes dans des sous-réseaux privés ; seul le load balancer est exposé à Internet.
- Analyse statique du code à chaque pull request.

## Pistes d'amélioration

- HTTPS : certificat ACM sur l'ALB et redirection HTTP vers HTTPS.
- Protection de la branche `main` : merge uniquement si tous les contrôles de la CI sont au vert.
- Bloquer la mise à jour du manifeste tant que l'analyse statique échoue (`needs: [build, code-quality, docker]`).

## Lancer le projet en local (sur une EC2)

**Machine utilisée :** EC2 t2.large (2 vCPU, 8 Go de RAM), Ubuntu 24.04, disque de **30 Go**
(8 Go ne suffisent pas pour les images Docker).

1. Récupérer le code : `git clone https://github.com/open-telemetry/opentelemetry-demo.git`
2. Vérifier l'espace disque avant de lancer : `df -h`
3. Lancer tous les conteneurs en arrière-plan : `docker compose up -d`
4. Vérifier qu'ils tournent : `docker compose ps`
5. Ouvrir le port 8080 dans le security group de l'EC2, **uniquement pour mon IP**
6. Ouvrir la boutique : `http://<IP publique de l'EC2>:8080`

**Choix de sécurité :** je n'ouvre que le port 8080 (l'entrée Envoy), et seulement pour mon adresse IP.
Les autres services (base de données, cache…) restent inaccessibles depuis Internet.

## Incidents rencontrés

- [Disque plein au lancement de Docker Compose](docs/incident-disque-plein.md)
