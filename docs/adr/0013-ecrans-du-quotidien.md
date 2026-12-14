# 0013 — Écrans du quotidien (lot 4)

Date : 2026-12-14 · Statut : proposée (choix 1 à 6 à confirmer par Yaya)

## Contexte
Le moteur R1–R5 (lots 1–2) et l'accès (lot 3) sont faits ; il manque les
écrans de tous les jours : US-02 à US-07, journal et déblocages. Les écrans
n'envoient que des commandes au moteur et n'affichent que sa projection :
aucun calcul d'argent dans l'interface (CDC, « Couches »).

## Décision

### Structure (`app/lib/src/quotidien/`)
- Navigation adaptative (ADR 0012) : Accueil, Journal, Budget, Coffres,
  Plus. Premiers réglages (jour de paie, épargne minimale 20 %) tant que la
  configuration manque.
- `envoyer()` : seule porte vers le moteur. Sur `DeblocageNecessaire`, la
  boîte R4 propose les voies réellement ouvertes (code de la personne de
  confiance ; urgence seulement si Q10 le permet et hors web), motif
  obligatoire, puis rejoue la commande avec la voie choisie.
- Projection en lecture via `etatFinancesProvider`, notifiée à chaque
  révision (l'état est un objet mutable unique).

### Ajouts au domaine (TDD)
- `SaisirDepense.frais` : frais de l'opérateur, comptés dans la catégorie
  Frais (Q15) et pris sur le même compte et le disponible, dans la même
  entrée du journal. R2 s'applique aux deux catégories ; annulation
  symétrique. Entrées anciennes sans `frais` : 0.
- `MoteurRegles.simuler()` : décision sans écriture (sauf clôtures échues),
  pour le résumé R1 avant validation (US-03).
- `MoteurRegles.journal()` : lecture du journal pour l'écran Journal.
- `versementMensuelCalcule()` : US-06, « versement calculé ».

## Choix pris sans question (à confirmer)
1. **Frais Mobile Money** : sur la dépense elle-même (ci-dessus), pas une
   seconde dépense : une seule opération, refusée ou acceptée en bloc.
2. **Modèles** : envoi, paiement marchand, achat de crédit = dépense sur le
   compte Mobile Money avec champ frais ; retrait = transfert vers les
   espèces avec frais. Achat de crédit pré-choisit une catégorie dont le nom
   contient « crédit » ou « communication ». Opérateurs proposés : Orange
   Money, MTN MoMo.
3. **Engagements** : création, arrêt et paiement (dépense liée, Q14) dès le
   lot 4, car R1 en dépend. Rappel la veille et statut payé / en retard :
   lot 5, avec les rapports.
4. **Versement calculé** : mois entiers jusqu'à l'échéance (au moins un),
   arrondi vers le haut. Saisie manuelle toujours possible.
5. **Personne de confiance** : secret TOTP de 20 octets généré sur
   l'appareil, montré une seule fois (QR dessiné localement + clé base32),
   validé par un premier code ; effacé si l'enrôlement est abandonné.
6. **Solde de départ** : positif ou nul à l'écran ; un compte banque déjà à
   découvert s'ouvre à 0 puis une dépense. Le domaine, lui, l'accepte.

## Hors lot 4
Rapports et graphiques (US-09), rappels d'engagements (US-08) : lot 5.
