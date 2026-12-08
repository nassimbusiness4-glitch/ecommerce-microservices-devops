# Recommendation – conteneurisation

Service des suggestions **"Vous aimerez aussi…"** (écrit en **Python**). Le Frontend lui demande quoi proposer au client ;
il récupère la liste des produits auprès de **Product Catalog**, en choisit quelques-uns et renvoie la sélection.

## Contexte : aucune instruction du développeur

Le README du service ne donnait aucune étape de build. J'ai donc lu le projet :
`requirements.txt` pour les dépendances, et `recommendation_server.py` pour le point d'entrée.

## Mon Dockerfile : une seule étape

Python est **interprété** : il n'y a pas de programme à compiler, donc pas d'artefact à séparer des outils de build.
Le Dockerfile installe les dépendances avec `pip`, copie le code et lance le fichier principal, à partir d'une image allégée `python:3.12-slim-bookworm`.

**Pourquoi copier `requirements.txt` avant le code :** les dépendances sont installées dans une couche à part, gardée en cache.
Quand seul le code change, Docker réutilise cette couche : le build passe de près de 2 minutes à quelques secondes.

## Construire et lancer

Depuis le dossier du service (`src/recommendation` du projet) :

```
docker build -t recommendationservice:v1 .
docker run recommendationservice:v1
```

## Ce que j'ai rencontré

Lancé seul, le conteneur s'arrête avec `OTEL_SERVICE_NAME environment variable must be set`.
En cherchant les appels à `must_map_env` dans le code, j'ai trouvé les **3 variables obligatoires** :

| Variable | Rôle |
|---|---|
| `OTEL_SERVICE_NAME` | Le nom du service, pour la surveillance (OpenTelemetry) |
| `PRODUCT_CATALOG_ADDR` | L'adresse de Product Catalog, dont il dépend |
| `RECOMMENDATION_PORT` | Le port sur lequel il écoute |

Elles dépendent de l'environnement de déploiement : elles seront fournies au lancement (Docker Compose, Kubernetes), pas écrites dans l'image.

## Application d'origine

[OpenTelemetry Demo](https://github.com/open-telemetry/opentelemetry-demo), projet open source sous licence Apache 2.0.
