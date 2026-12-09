import 'dart:async';

import 'package:finance_data/finance_data.dart';
import 'package:finance_stricte/src/application.dart';
import 'package:finance_stricte/src/fournisseurs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(FutureOr<BaseFinance> Function(Ref) base) => ProviderScope(
  overrides: [baseFinanceProvider.overrideWith(base)],
  child: const ApplicationFinance(),
);

void main() {
  testWidgets('affiche un message générique si la base ne s’ouvre pas', (
    tester,
  ) async {
    await tester.pumpWidget(_app((_) => throw Exception('détail interne')));
    await tester.pump();
    expect(find.text('Impossible d’ouvrir la base.'), findsOneWidget);
    expect(find.textContaining('détail interne'), findsNothing);
  });

  testWidgets('refuse explicitement si le chiffrement est absent', (
    tester,
  ) async {
    await tester.pumpWidget(_app((_) => throw const ChiffrementIndisponible()));
    await tester.pump();
    expect(
      find.text('Chiffrement indisponible : ouverture refusée.'),
      findsOneWidget,
    );
  });

  testWidgets('indicateur pendant l’ouverture', (tester) async {
    final attente = Completer<BaseFinance>();
    await tester.pumpWidget(_app((_) => attente.future));
    expect(find.text('Finance stricte'), findsOneWidget);
    expect(find.text('Base chiffrée prête.'), findsNothing);
  });
}
