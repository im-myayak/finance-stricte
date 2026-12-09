# 0008 — Horloge de confiance

Date : 2026-12-09 · Statut : acceptée

## Contexte
Le quota d'urgence (R4, 1 par trimestre) et les échéances de coffre (R3)
dépendent de la date, que l'utilisateur contrôle. Q19 : contrôler l'heure
réseau quand une connexion existe ; hors-ligne, la limite est acceptée.

## Décision
`HorlogeDeConfiance` (domaine) avec trois ports : `HeureSysteme`,
`HeureReseau` (rend `null` sans connexion) et `StockageSecurise`.

- `maintenant()` : refuse tout recul au-delà de `toleranceRecul` par rapport à
  la plus grande date vue (mémorisée dans le Keystore / Keychain) ; dans la
  tolérance, rend la plus grande date vue (temps monotone).
- `fiabilite()` : `verifieeReseau`, `horsLigne` ou `ecartSuspect` (écart avec
  l'heure réseau > `ecartTolere`). Le moteur bloque R3 et R4 sur
  `ecartSuspect`.
- Toutes les dates du domaine sont en UTC. La Guinée est en UTC+0 sans heure
  d'été : la date UTC est la date locale.

## Conséquences
- Avancer la date hors-ligne reste indétectable (limite acceptée, Q19).
- Les valeurs de `ecartTolere` et `toleranceRecul` sont à fixer par Yaya
  (question ouverte) ; le domaine ne porte aucune valeur par défaut.
