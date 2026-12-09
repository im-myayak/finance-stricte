import 'dart:io';

import 'package:finance_data/finance_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'coffre_cles_securise.dart';

final coffreClesProvider = Provider<CoffreCles>((ref) => CoffreClesSecurise());

/// Base chiffrée, ouverte une seule fois pour toute l'application.
///
/// Pas de nouvelle tentative automatique (Riverpod 3 réessaie par défaut) :
/// une clé refusée ou un chiffrement absent ne se corrige pas en réessayant.
final baseFinanceProvider = FutureProvider<BaseFinance>(retry: _jamais, (
  ref,
) async {
  final cle = await GestionnaireCleBase(ref.watch(coffreClesProvider))
      .obtenirOuCreer();
  final dossier = await getApplicationSupportDirectory();
  final base = BaseFinance(
    ouvrirBaseChiffree(File('${dossier.path}/finance.db'), cle),
  );
  ref.onDispose(base.close);
  return base;
});

Duration? _jamais(int tentative, Object erreur) => null;
