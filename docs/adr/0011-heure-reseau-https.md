# 0011 — Heure réseau par HTTPS

Date : 2026-12-09 · Statut : acceptée

## Contexte
Q19 : contrôler l'heure réseau quand une connexion existe ; R3/R4 bloqués si
l'écart est suspect (10 min, ADR 0009 point 9). L'app n'avait aucune
permission réseau.

## Décision
- `HeureReseauHttps` : requête `HEAD` vers `https://www.cloudflare.com/`,
  puis `https://www.google.com/`, délai 4 s, en-tête `Date`. Pas de cookie,
  pas de paramètre, agent `finance-stricte` : aucune donnée personnelle.
- TLS authentifie le serveur : un réseau hostile ne peut pas fausser l'heure
  comme avec NTP en clair. Précision à la seconde, suffisante.
- Android : permission `INTERNET`, trafic en clair interdit,
  `network_security_config` qui n'accepte que les autorités du système (une
  autorité ajoutée par l'utilisateur permettrait d'intercepter la requête et
  de servir une fausse heure).

## Conséquences
- Ces deux hébergeurs voient l'adresse IP et l'heure des contrôles.
- Sans réseau, l'heure du système fait foi (limite acceptée, Q19).
