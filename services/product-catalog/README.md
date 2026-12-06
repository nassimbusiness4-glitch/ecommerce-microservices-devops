# Product Catalog – conteneurisation

Service qui fournit la liste des produits de la boutique (écrit en **Go**).
Il n'a pas de page web : il répond en gRPC aux autres services (frontend, recommendation, checkout).

## Mon Dockerfile : multi-stage

- **Étape `builder`** (image `golang:1.22-alpine`) : copie du code, téléchargement des dépendances (`go mod download`), compilation (`go build`).
- **Étape `release`** (image `alpine`) : on n'y copie **que** le programme compilé et le dossier `products` (les 10 produits).

**Pourquoi :** l'image finale ne contient ni les outils de compilation ni le code source.
Elle est plus légère et présente moins de failles possibles (approche DevSecOps).

## Construire et lancer

Depuis le dossier du service (`src/product-catalog` du projet) :

```
docker build -t product-catalog:v2 .
docker run product-catalog:v2
```

Résultat attendu (celui annoncé par le README du développeur) :

```
Loaded 10 products
Product Catalog gRPC server started on port: 8088
```

## Ce que j'ai rencontré

1. **v1 : le conteneur s'arrêtait** avec `Environment Variable Not Set: "PRODUCT_CATALOG_PORT"`.
   J'avais défini la variable avec `export` sur la machine, mais un conteneur ne voit pas l'environnement de la machine.
   **Correction :** ajout de `ENV PRODUCT_CATALOG_PORT=8088` dans le Dockerfile (v2).
2. **Faute de frappe** dans `ENTRYPOINT` (un crochet en trop), repérée en relisant le fichier avant de reconstruire.
3. **Build long** (environ 6 minutes pour `go build`) : la compilation repart de zéro à chaque modification du code.

## Mesures

| Image | Taille |
|---|---|
| `product-catalog:v2` (mon Dockerfile) | ~56 Mo |
| Image officielle `ghcr.io/open-telemetry/demo:2.1.3-product-catalog` | ~31 Mo |

**Piste d'amélioration :** le Dockerfile officiel copie `go.mod` et `go.sum` avant le reste du code,
ce qui permet de réutiliser le cache des dépendances et d'accélérer les builds suivants. Reste à comprendre l'écart de taille.

## Application d'origine

[OpenTelemetry Demo](https://github.com/open-telemetry/opentelemetry-demo), projet open source sous licence Apache 2.0.
