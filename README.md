# E-commerce microservices – projet DevOps

Projet personnel de mise en pratique DevOps sur une application e-commerce réaliste,
composée d'une quinzaine de microservices écrits dans différents langages.

## L'application

Boutique en ligne de démonstration (produits d'astronomie) issue du projet open source
[OpenTelemetry Demo](https://opentelemetry.io/docs/demo/).
Le code de l'application n'est pas le mien : mon travail porte sur tout ce qui permet de la faire tourner.

Schéma des services et de leurs liens : [docs/architecture.md](docs/architecture.md)

## Mon travail DevOps (en cours)

- [x] Préparation de l'environnement de travail : compte AWS, utilisateur IAM, instance EC2 Ubuntu 24.04, installation de Docker, kubectl et Terraform
- [x] Lancement local de l'application (Docker Compose) : 26 conteneurs sur l'EC2
- [x] Conteneurisation de services Go, Java et Python : [Product Catalog](services/product-catalog/) (Go) · [Ad](services/ad/) (Java) · [Recommendation](services/recommendation/) (Python)
- [x] Infrastructure AWS avec Terraform ([eks/](eks/)) : VPC sur 3 zones (sous-réseaux publics et privés, NAT Gateway), cluster EKS 1.36 avec node group, [state distant](eks/backend/) dans S3 avec verrou natif
- [x] Déploiement des microservices sur Amazon EKS, exposition par un Service LoadBalancer, installation de l'AWS Load Balancer Controller (IRSA) : [procédure](docs/deploiement-eks.md)
- [x] Exposition par Ingress : Application Load Balancer créé par le controller, routage par nom d'hôte ([procédure](docs/deploiement-eks.md#5-exposer-lapplication-avec-un-ingress-application-load-balancer))
- [x] Nom de domaine réel : délégation DNS à Route 53, enregistrement A Alias vers l'ALB, boutique sur `www.nassim-devops.xyz` ([procédure](docs/deploiement-eks.md#6-nom-de-domaine-réel-avec-route-53))
- [x] CI/CD du service Product Catalog : GitHub Actions (build, tests, analyse statique, image Docker, mise à jour du manifeste) et déploiement GitOps avec Argo CD sur EKS ([procédure](docs/ci-cd.md))
- [ ] HTTPS : certificat ACM sur l'ALB, redirection HTTP vers HTTPS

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
