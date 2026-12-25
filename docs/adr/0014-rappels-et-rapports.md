# 0014 — Rappels et rapports (lot 5)

Date : 2026-12-15 · Statut : proposée (choix 1 validé par Yaya le 2026-12-15)

## Contexte
Lot 5 « Suivi » du CDC : US-08 (échéances fixes : montant et jour du mois,
rappel la veille, statut payé / en retard) et US-09 (bilan du mois :
revenus, dépenses par catégorie, épargne, dépassements ; graphiques
mensuels sur 12 mois). Création, arrêt et paiement des engagements sont
faits depuis le lot 4 (ADR 0013, choix 3).

## Décision

### Domaine (Dart pur, TDD) — `domain/lib/src/suivi/`
- `Engagement.totalPaye` : somme des dépenses liées non annulées, tenue
  par la projection (rejouée depuis le journal, annulation symétrique).
- `echeances(g)` : le jour du mois de l'engagement (ramené au dernier jour
  des mois courts), à partir de la création, avant l'arrêt éventuel.
- `statutEcheances(g, jour)` : à venir, à payer aujourd'hui, en retard,
  payé, terminé ; reste dû ; nombre d'échéances en retard.
- `rappelsEcheances(etat, jour)` : rappels la veille des échéances non
  couvertes des 62 prochains jours, avec le reste à payer.
- `Bilans.calculer(journal)` : un bilan par période de paie (Q5),
  recalculé depuis le journal seul. Opérations annulées exclues ;
  déblocages R4 conservés même si l'opération est annulée (CDC : « un
  déblocage n'efface rien »).
- `Besoin.depuisDonnees` : relecture des besoins inscrits au journal.

### Application
- Notifications : `flutter_local_notifications` 23 (CDC), alarme inexacte
  Android (aucune permission d'alarme exacte), replanifiées au redémarrage
  par le plugin. Toutes les notifications sont remplacées à chaque
  révision de la projection (paiement, annulation, nouvel engagement…),
  au plus 60 (iOS en garde 64). Effacées avec les données (Q16).
- Rappel à 9 h, heure de Conakry (UTC, comme le reste de l'app).
- Autorisation demandée depuis l'écran Engagements (« Activer les
  rappels »), jamais au démarrage.
- Écran Rapports (Accueil › « Bilan du mois », Plus › Rapports) : choix de
  la période, bilan, dépenses par catégorie, déblocages avec motif et voie,
  barres revenus / dépenses / épargne sur 12 périodes (`fl_chart`, CDC),
  plus le tableau des valeurs exactes (lecteurs d'écran).
- Échéances en retard, du jour ou du lendemain affichées sur l'accueil ;
  bouton « Payer » sur chaque engagement (dépense liée pré-remplie).
- Android : `compileSdk = 37` et désucrage de la bibliothèque Java
  (exigés par le plugin), permissions `POST_NOTIFICATIONS` et
  `RECEIVE_BOOT_COMPLETED`. iOS : délégué `UNUserNotificationCenter`.

## Choix

1. **Contenu de la notification : nom et montant** (« Échéance demain :
   Maison », « 500 000 GNF à payer le 5 janv. 2027. »). Choix de Yaya le
   2026-12-15, contre la recommandation (texte neutre). Écart assumé à
   l'esprit MASVS (MASVS-PRIVACY / MASVS-STORAGE) et au CDC (« aucune
   donnée financière » hors de l'app) :
   - Android : visibilité « privée » ; sur un écran verrouillé sécurisé,
     seul le nom de l'app paraît si le téléphone masque les contenus
     sensibles. iOS : dépend du réglage « Afficher les aperçus ».
   - Le plugin garde les notifications planifiées en clair dans les
     préférences partagées de l'app (Android) pour les replanifier au
     redémarrage : nom et montant y sont stockés hors de la base chiffrée.
     `allowBackup="false"` limite l'exposition. À revoir à l'audit (lot 6).
2. **Rapprochement paiement / échéance** : les paiements couvrent les
   échéances dans l'ordre, la plus ancienne d'abord, qu'ils soient faits
   avant ou après la date. Un paiement d'avance couvre l'échéance suivante
   (pas de rappel pour elle) ; un paiement partiel laisse l'échéance due
   pour le reste.
3. **« Mois » du bilan = période de paie** (Q5), pas le mois civil. Les
   graphiques montrent les 12 dernières périodes.
4. **Épargne du bilan** = entrées dans les coffres (part R1 des revenus,
   versements, disponible versé à la clôture, Q4). Les sorties de coffre
   par déblocage et les dépenses liées à un coffre sont affichées à part.
5. **Web** : aucune notification planifiée (le plugin ne le permet pas dans
   le navigateur) ; les échéances sont signalées dans l'app.
6. **Personne de confiance non désignée (Q12)** : rappel dans l'app
   (onglet Plus, depuis le lot 4), pas de notification.

## Conséquences
- Les montants d'un bilan ne sont jamais stockés : le journal reste la
  seule source (R5). Le calcul relit tout le journal à chaque révision,
  ce qui reste léger pour des années de saisies ; à mesurer en lot 6.
- Les graphiques convertissent les montants en `double` pour la hauteur
  des barres seulement ; les valeurs affichées restent des `Gnf` entiers.
