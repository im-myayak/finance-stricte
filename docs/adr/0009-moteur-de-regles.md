# 0009 — Moteur de règles R1–R4

Date : 2026-12-09 · Statut : acceptée

## Décision
- **Event sourcing** : l'interface envoie une `Commande` ; `Decideur` (fonction
  pure de l'état, de la commande et du contexte) rend `Acceptee`, `Refusee`
  (`CodeRefus` typé) ou `DeblocageRequis` (liste de `Besoin`). Les événements
  acceptés passent par `RegistreJournal` puis mettent à jour `EtatFinances`,
  projection reconstruite en rejouant le journal.
- Les montants calculés (répartition R1, part prise sur une réserve…) sont
  inscrits au journal : le rejeu ne recalcule rien.
- Une annulation applique l'inverse de l'événement cité (R5).
- `MoteurRegles` sérialise les commandes, clôt les périodes échues avant
  chaque commande, vérifie les codes TOTP et copie quota d'urgence et
  derniers codes dans le stockage sécurisé (Q17).
- `VerificateurTotp` : RFC 6238, SHA-1, 6 chiffres, 30 s, ±1 pas ; usage
  unique par pas consommé.

## Règles appliquées (réponses Q1–Q18)
| Règle | Implémentation |
|---|---|
| R1, Q1, Q2 | Salaire : dus reportés d'engagements, engagements de la période, dus de coffres, versements de la période ; le manque devient un dû. Obligations prélevées une seule fois par période. Tout revenu paie d'abord les dus. |
| Q3 bis | Revenu hors salaire : dus d'abord, puis répartition libre, somme ≥ minimum (20 % par défaut), arrondi vers le haut. |
| Q4, Q14 | Clôture : disponible restant + reste des réserves d'engagement payées → coffre de fin de période. Un découvert du disponible est reporté. |
| Q5 | Période de paie ; une opération compte dans la période de sa date. |
| R2, Q6 | Dépassement de plafond ou de disponible → déblocage ; dépense marquée `depassement`. Baisse de plafond immédiate ; hausse à la période suivante, ou immédiate par R4. |
| R3, Q7, Q11 | Sortie d'un coffre verrouillé → R4. Modification plus stricte libre, sinon R4 (confiance). À terme (objectif atteint ou libéré) : l'argent ne sort que par une dépense liée. |
| R4, Q9, Q10 | Urgence : 1 par trimestre civil, partagée ; ≤ 25 % du solde du coffre ou ≤ plafond + 25 %. Confiance : sans limite, code à usage unique. Motif obligatoire. Horloge suspecte → refus (Q19). |
| Q8 | Dépense / transfert : libre 24 h, puis R4. Revenu / versement de coffre : R4. |
| Q12, Q13 | Personne de confiance optionnelle ; remplacement avec l'ancienne : 7 jours ; sans : urgence consommée + 30 jours. |
| Q15, Q18 | Transferts hors budget, frais en catégorie Frais plafonnée. Solde négatif refusé en espèces / Mobile Money (non déblocable), autorisé en banque. |

## Choix validés par Yaya (2026-12-09)
1. Disponible insuffisant (sans dépassement de plafond) : personne de confiance
   seulement ; l'urgence passe par un déblocage de coffre (≤ 25 %).
2. Assouplissement d'un coffre (Q7) : personne de confiance seulement.
3. Période sans salaire : à la clôture, ses obligations deviennent des dus
   (sauf engagements et coffres créés après son début).
4. Seule la période ouverte accepte des opérations ; une date dans une période
   clôturée est refusée.
5. Baisse du minimum d'épargne : effet à la période suivante ; jamais sous 1 %.
6. Arrêt d'un engagement : effet à la période suivante.
7. Annulation d'un revenu : seulement le dernier, si ses réserves et parts de
   coffre n'ont pas été consommées.
8. Jour de paie modifiable dans la configuration, sans approbation. Garde-fou
   (proposé) : effet à la fin de la période en cours, puis une période de
   transition d'au moins 15 jours jusqu'au nouveau jour de paie. La période en
   cours n'est jamais raccourcie, sinon un changement remettrait les plafonds
   à zéro (contournement de R2).
9. Horloge : écart toléré avec l'heure réseau 10 min, recul toléré 5 s
   (valeurs à injecter au branchement de `HorlogeDeConfiance`, lot 3/4).
