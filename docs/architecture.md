# Architecture de l'application (version 2.1.3)

Schéma construit à partir du fichier `docker-compose.yml` du projet (blocs `depends_on`
et adresses `…_ADDR` de chaque service). Il correspond à la version qui tourne sur mon EC2.

Référence officielle (dernière version de la démo) : [OpenTelemetry Demo – Architecture](https://opentelemetry.io/docs/demo/architecture/)

```mermaid
graph TD
    client[Navigateur / appli mobile] --> proxy[Frontend Proxy - Envoy :8080]
    loadgen[Load Generator - Locust] --> proxy

    proxy --> frontend[Frontend]
    proxy --> images[Image Provider]
    proxy --> flagdui[Flagd UI]

    frontend --> ad[Ad]
    frontend --> catalog[Product Catalog]
    frontend --> cart[Cart]
    frontend --> currency[Currency]
    frontend --> recommendation[Recommendation]
    frontend --> shipping[Shipping]
    frontend --> checkout[Checkout]

    recommendation --> catalog
    cart --> valkey[(Valkey - paniers)]
    shipping --> quote[Quote]

    checkout --> cart
    checkout --> catalog
    checkout --> currency
    checkout --> shipping
    checkout --> payment[Payment]
    checkout --> email[Email]
    checkout --> kafka[(Kafka - file de messages)]

    kafka --> accounting[Accounting]
    kafka --> fraud[Fraud Detection]
    accounting --> postgres[(PostgreSQL)]
```

## Ce que le schéma ne montre pas (pour rester lisible)

- **flagd** (feature flags) : presque tous les services l'interrogent.
- **La surveillance** : chaque service envoie ses traces, métriques et logs à l'**OpenTelemetry Collector**,
  qui les transmet à **Jaeger** (traces), **Prometheus** (métriques), **OpenSearch** (logs) et **Grafana** (tableaux de bord).

## Le service central : Checkout

Quand un client passe commande, **checkout** appelle cart, product catalog, currency, shipping, payment et email,
puis dépose la commande dans **Kafka**. Accounting et Fraud Detection la traitent ensuite en arrière-plan.
Si **currency** tombe, on peut encore remplir son panier, mais plus commander.
