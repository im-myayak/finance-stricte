import 'dart:isolate';

/// Téléphone : dans un isolat, l'écran reste fluide.
Future<T> calculLourd<T>(Future<T> Function() calcul) => Isolate.run(calcul);
