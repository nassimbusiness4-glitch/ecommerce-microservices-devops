# Ad – conteneurisation

Service qui choisit les **publicités** affichées dans la boutique, en fonction du contexte (écrit en **Java**, construit avec **Gradle**).
Il n'a pas de page web : il répond en gRPC au Frontend.

## Mon Dockerfile : multi-stage, du JDK au JRE

- **Étape `builder`** (image `eclipse-temurin:21-jdk`) : copie des fichiers Gradle **seuls**, téléchargement des dépendances
  (`./gradlew downloadRepos`), **puis** copie du code et build (`./gradlew installDist`).
- **Étape finale** (image `eclipse-temurin:21-jre`) : on récupère l'application construite et on la lance.

**Pourquoi le JRE dans l'image finale (et pas Alpine, comme pour le service Go) :** une application Java est livrée en fichiers `.jar`,
qui ont besoin d'une **JVM** pour s'exécuter. L'image finale contient donc le JRE (de quoi exécuter Java), sans le JDK (de quoi compiler) : elle est plus légère.

**Pourquoi copier les fichiers Gradle avant le code :** les dépendances sont téléchargées dans une couche à part, gardée en cache.
Une modification du code ne les fait pas retélécharger : les builds suivants sont plus rapides.

## Construire et lancer

Depuis le dossier du service (`src/ad` du projet) :

```
docker build -t adservice:v1 .
docker run adservice:v1
```

Résultat attendu :

```
Ad service started, listening on 9099
```

## Ce que j'ai rencontré

1. **Le README du service contenait des pièges** : deux chemins différents pour le lanceur (le bon : `build/install/opentelemetry-demo-ad/bin/Ad`,
   vérifié avec `ls`), et le port `8080`, déjà utilisé sur ma machine par le reverse proxy Envoy de l'application.
2. **JDK et JRE** : Ubuntu ne propose que des paquets JRE quand Java manque. Pour **compiler** il faut le JDK (version 17 minimum d'après la doc).
3. **Avertissements sans gravité** : `SLF4J(W): No SLF4J providers were found` (bibliothèque de logs sans configuration) et des `Deprecated` au build.

## Application d'origine

[OpenTelemetry Demo](https://github.com/open-telemetry/opentelemetry-demo), projet open source sous licence Apache 2.0.
