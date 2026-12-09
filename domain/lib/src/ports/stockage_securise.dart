/// Port : petit stockage clé/valeur protégé par le Keystore / Keychain.
///
/// Sert à ce qui doit survivre à une restauration de sauvegarde ancienne
/// (Q17 : quota d'urgence, dernier code de confiance utilisé) et à
/// l'horloge de confiance (plus grande date vue).
abstract interface class StockageSecurise {
  Future<String?> lire(String cle);
  Future<void> ecrire(String cle, String valeur);
  Future<void> supprimer(String cle);
}

final class StockageSecuriseEnMemoire implements StockageSecurise {
  final Map<String, String> valeurs = {};

  @override
  Future<String?> lire(String cle) async => valeurs[cle];

  @override
  Future<void> ecrire(String cle, String valeur) async => valeurs[cle] = valeur;

  @override
  Future<void> supprimer(String cle) async => valeurs.remove(cle);
}
