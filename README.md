# Finance stricte

Application de gestion financière stricte, Android, iPhone et web, en français,
montants en francs guinéens (GNF). Hors-ligne d'abord.

Le cahier des charges et le dossier technique font foi. Règles produit :
R1 épargne d'abord, R2 budget bloquant, R3 coffres verrouillés,
R4 déblocage tracé, R5 journal en ajout seul chaîné.

## Structure

```
domain/   Dart pur : types métier et règles R1–R5 (TDD, couverture ≥ 90 %)
data/     Dart pur : Drift + SQLite3MultipleCiphers (mode SQLCipher)
app/      Flutter : écrans, Riverpod, flutter_secure_storage
docs/adr/ Décisions d'architecture
tool/     Scripts (seuil de couverture)
```

## Commandes

```sh
flutter pub get                                  # tout le workspace
(cd domain && dart test)
(cd data && dart test)                           # télécharge le binaire SQLite3MC
(cd data && dart run build_runner build)         # code Drift
(cd app && flutter test)
flutter analyze

# couverture du domaine
(cd domain && dart run coverage:test_with_coverage)
dart run tool/verifier_couverture.dart domain/coverage/lcov.info 90
```

```sh
# version web (WebAssembly, ADR 0012) dans app/build/web
tool/construire_web.sh /finance-stricte/
```

Flutter 3.50.2 (Dart 3.14).
