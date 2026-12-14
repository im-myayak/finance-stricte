import 'package:finance_stricte/src/widgets/pave_pin.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<List<String>> monter(WidgetTester t, {bool actif = true}) async {
    final saisis = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PavePin(onSaisi: (p) async => saisis.add(p), actif: actif),
        ),
      ),
    );
    return saisis;
  }

  testWidgets('clavier physique : chiffres, pavé numérique, effacement', (
    t,
  ) async {
    final saisis = await monter(t);
    for (final k in [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit9, // effacé juste après
      LogicalKeyboardKey.backspace,
      LogicalKeyboardKey.numpad4,
      LogicalKeyboardKey.numpad0,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit5,
    ]) {
      await t.sendKeyEvent(k);
    }
    await t.pump();
    expect(saisis, ['124075']);
  });

  testWidgets('autres touches ignorées', (t) async {
    final saisis = await monter(t);
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(saisis, isEmpty);
  });

  testWidgets('pavé inactif (attente) : le clavier ne saisit rien', (t) async {
    final saisis = await monter(t, actif: false);
    for (var i = 0; i < 6; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.digit3);
    }
    await t.pump();
    expect(saisis, isEmpty);
  });
}
