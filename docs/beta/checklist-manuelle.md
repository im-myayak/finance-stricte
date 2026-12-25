# Checklist manuelle avant chaque version (CDC « Tests »)

## Testeurs (bêta)
- [ ] Premier lancement : PIN, biométrie, jour de paie, comptes.
- [ ] Salaire : engagements puis coffres prélevés d'abord (R1), reste
      disponible correct.
- [ ] Dépense au-delà d'un plafond : **refusée** (R2) ; message clair.
- [ ] Retrait d'un coffre avant l'échéance : refusé sans déblocage (R3).
- [ ] Déblocage d'urgence avec motif ; une seconde urgence le même
      trimestre est refusée (R4).
- [ ] Personne de confiance : QR scanné, code accepté une seule fois.
- [ ] Annulation d'une dépense dans les 24 h ; le journal la garde (R5).
- [ ] Rappel d'échéance reçu la veille ; rapport du mois lisible.
- [ ] Sauvegarde puis restauration sur le même téléphone.

## Sécurité (MASTG, développeur)
- [ ] Changer la date du téléphone : déblocages et échéances bloqués
      quand le réseau montre l'écart (Q19).
- [ ] Restaurer une vieille sauvegarde : quota d'urgence toujours
      consommé (Q17).
- [ ] Téléphone rooté (Magisk) : urgence refusée, personne de confiance
      acceptée avec l'avertissement ; l'entrée du journal porte la marque
      (Q21). Téléphone sain : aucun avertissement.
- [ ] Biométrie : ajouter une empreinte → la biométrie est invalidée, le
      PIN est redemandé (revue lot 3 n° 8).
- [ ] `adb logcat` pendant tout un parcours, y compris un plantage
      provoqué : aucun montant, nom ni motif (Q22).
- [ ] `adb backup` et transfert d'appareil : aucune donnée copiée.
- [ ] Sélecteur d'apps et capture d'écran : contenu masqué.
- [ ] Journal des plantages : export lisible, sans chiffres saisis.
- [ ] Rapport MobSF de la CI relu ; constats reportés dans
      `docs/securite/audit-masvs-l2.md`.
