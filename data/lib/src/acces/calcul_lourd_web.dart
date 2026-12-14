/// Navigateur : pas d'isolat. Le calcul se fait sur le fil principal ; les
/// paramètres Argon2id ne sont jamais réduits pour autant (ADR 0012).
Future<T> calculLourd<T>(Future<T> Function() calcul) => calcul();
