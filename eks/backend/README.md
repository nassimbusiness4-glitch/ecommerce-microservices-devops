# Backend Terraform : où est rangé le state

Ce dossier crée, avec Terraform, le **bucket S3 qui stockera le state** de l'infrastructure AWS du projet (VPC et cluster EKS).

## Pourquoi un backend distant

Le state (`terraform.tfstate`) est la mémoire de Terraform : la liste de tout ce qu'il a créé.

- **En local**, sur le poste de celui qui lance Terraform, il n'est pas partagé : un collègue qui récupère le code aurait un Terraform « vide », qui tenterait de recréer des ressources déjà existantes.
- **Dans Git**, il exposerait des informations sensibles en clair (adresses réseau, réglages d'infrastructure, parfois des secrets).

La bonne pratique est donc un **remote backend** : un bucket S3 unique et partagé, avec un **verrou** (*state locking*) qui empêche deux `terraform apply` simultanés.

## Mon choix : le verrou natif S3

Pour le verrou, j'utilise l'option `use_lockfile = true` du backend S3 (disponible depuis Terraform 1.10) plutôt qu'une table DynamoDB : le verrouillage par DynamoDB est déprécié dans la documentation Terraform. Résultat : une ressource de moins à créer et à maintenir. Ce dossier ne contient donc que le bucket.

## Ce qui est créé

| Ressource | Nom | Rôle |
|---|---|---|
| `aws_s3_bucket` | `nassimops-eks-state-bucket` (us-east-1) | Le coffre du state ; le verrou y est posé automatiquement pendant chaque commande Terraform |

## Utilisation

```
terraform init
terraform plan
terraform apply
```

Ce bucket doit exister **avant** le premier `terraform init` du projet EKS, qui y rangera son state.

## Ce qui ne va pas dans Git

Le `.gitignore` à la racine du dépôt exclut `.terraform/` (provider téléchargé), `*.tfstate` (le state de ce dossier reste local) et `*.tfvars`.
Le fichier `.terraform.lock.hcl`, lui, est versionné : il fige la version du provider AWS pour que tout le monde utilise la même.
