# Fiche Google Play (test fermé, lot 6)

Textes à coller dans la Play Console (Présence sur le Play Store › Fiche
principale). Langue : français (fr-FR). Limites Play : nom 30 caractères,
description courte 80, description longue 4 000.

## Nom de l'application (16 / 30)
Finance stricte

## Description courte (78 / 80)
Budget en francs guinéens qui protège votre épargne d'abord, même de vous-même

## Description longue
Finance stricte est un budget personnel en francs guinéens (GNF), conçu
pour tenir ses décisions. L'application ne se contente pas de compter :
elle applique des règles que vous ne pouvez pas contourner sur un coup de
tête.

Épargne d'abord
À chaque salaire, vos engagements fixes (loyer, terrain, scolarité…) puis
vos coffres d'épargne sont servis en premier. Ce qui reste devient votre
disponible pour le mois.

Budget bloquant
Chaque catégorie a un plafond. Une dépense qui le dépasse est refusée,
sauf déblocage tracé.

Coffres verrouillés
Un coffre (moto, maison, études…) reste fermé jusqu'à son échéance ou son
objectif.

Déblocage encadré
Pour sortir de la règle : le code à usage unique d'une personne de
confiance, ou une urgence par trimestre, toujours avec un motif. Tout est
inscrit dans un journal infalsifiable : on peut annuler une opération,
jamais l'effacer.

Pensé pour la Guinée
Espèces, banque et Mobile Money (Orange Money, MTN MoMo), frais saisis
depuis le SMS, montants affichés en GNF sans décimales.

Suivi
Rappel la veille de chaque échéance, bilan du mois et graphiques sur
12 mois.

Vos données restent chez vous
Aucun compte, aucun serveur, aucune publicité. Tout fonctionne sans
internet. La base est chiffrée (AES-256) et protégée par un code PIN et la
biométrie. Sauvegarde chiffrée par un mot de passe que vous seul
connaissez.

Version bêta : merci de signaler tout problème à l'organisateur du test.

## Catégorie et coordonnées
- Type : application · Catégorie : Finance · Tags : budget, épargne,
  finances personnelles.
- E-mail de contact (obligatoire, affiché publiquement) : à compléter
  (adresse dédiée à l'app, pas l'adresse personnelle).
- Site web : https://im-myayak.github.io/finance-stricte/
- Règles de confidentialité :
  https://im-myayak.github.io/finance-stricte/confidentialite.html

## Formulaire « Sécurité des données »
- L'application collecte-t-elle ou partage-t-elle des données
  utilisateur ? **Non** (rien ne quitte le téléphone ; l'appel d'heure ne
  transmet aucune donnée utilisateur).
- Chiffrement en transit : sans objet (aucune donnée envoyée).
- Suppression des données : désinstaller l'app ; pas de compte.

## Éléments graphiques
| Élément | Format Play | Statut |
|---|---|---|
| Icône | PNG 512 × 512, 32 bits, ≤ 1 Mo | À créer (l'icône actuelle est celle de Flutter) |
| Image de présentation | PNG ou JPEG 1024 × 500 | À créer |
| Captures téléphone | 2 à 8, PNG ou JPEG, côté de 320 à 3 840 px, rapport ≤ 2:1 | Voir ci-dessous |

`FLAG_SECURE` bloque les captures en version publiée : les faire sur un
build de débogage (`flutter run`) ou sur la version web, avec un jeu de
données fictif (aucun vrai montant ni nom).

Captures prévues, dans l'ordre :
1. Accueil : disponible du mois, comptes et prochain engagement.
2. Saisie d'un salaire : résumé R1 (engagements, coffres, disponible).
3. Dépense refusée : plafond de catégorie dépassé (R2).
4. Coffre verrouillé avec sa barre d'objectif (R3).
5. Dialogue de déblocage : personne de confiance ou urgence, motif (R4).
6. Journal : opérations et annulation, rien n'est effacé (R5).
7. Rapport du mois et graphique sur 12 mois.
8. Écran Plus : PIN, biométrie, sauvegarde chiffrée.

Jeu de données fictif suggéré : salaire 5 000 000 GNF le 25 ; Loyer
1 500 000 ; coffre « Moto » objectif 30 000 000 ; catégories Alimentation
(plafond 1 200 000) et Transport (400 000) ; comptes Espèces, Banque,
Orange Money.
