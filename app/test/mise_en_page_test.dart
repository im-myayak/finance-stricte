import 'package:finance_stricte/src/widgets/mise_en_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _destinations = [
  Destination(
    libelle: 'Accueil',
    icone: Icons.home_outlined,
    iconeActive: Icons.home,
  ),
  Destination(
    libelle: 'Coffres',
    icone: Icons.savings_outlined,
    iconeActive: Icons.savings,
  ),
];

Future<void> _taille(WidgetTester t, double l, double h) async {
  t.view.physicalSize = Size(l, h);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Widget _cadre({int selection = 0, ValueChanged<int>? onSelection}) =>
    MaterialApp(
      home: CadreAdaptatif(
        destinations: _destinations,
        selection: selection,
        onSelection: onSelection ?? (_) {},
        body: const Text('contenu'),
      ),
    );

void main() {
  test('classes de largeur Material 3', () {
    expect(Largeur.pour(360), Largeur.compacte);
    expect(Largeur.pour(599.9), Largeur.compacte);
    expect(Largeur.pour(600), Largeur.moyenne);
    expect(Largeur.pour(1023), Largeur.moyenne);
    expect(Largeur.pour(1024), Largeur.etendue);
    expect(Largeur.pour(1920), Largeur.etendue);
  });

  testWidgets('téléphone : barre de navigation en bas', (t) async {
    await _taille(t, 390, 844);
    await t.pumpWidget(_cadre());
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('tablette : rail compact avec libellés', (t) async {
    await _taille(t, 800, 1100);
    await t.pumpWidget(_cadre());
    final rail = t.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.extended, isFalse);
    expect(rail.labelType, NavigationRailLabelType.all);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('ordinateur : rail déployé, sélection transmise', (t) async {
    await _taille(t, 1440, 900);
    int? choisi;
    await t.pumpWidget(_cadre(onSelection: (i) => choisi = i));
    expect(
      t.widget<NavigationRail>(find.byType(NavigationRail)).extended,
      isTrue,
    );
    await t.tap(find.text('Coffres'));
    expect(choisi, 1);
  });

  testWidgets('une seule destination : pas de navigation', (t) async {
    await _taille(t, 1440, 900);
    await t.pumpWidget(
      MaterialApp(
        home: CadreAdaptatif(
          destinations: _destinations.sublist(0, 1),
          selection: 0,
          onSelection: (_) {},
          body: const Text('contenu'),
        ),
      ),
    );
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('colonne de lecture : largeur bornée sur grand écran', (t) async {
    await _taille(t, 1440, 900);
    await t.pumpWidget(
      const MaterialApp(
        home: ColonneLecture(
          largeurMax: LargeurContenu.formulaire,
          child: SizedBox.expand(key: Key('c')),
        ),
      ),
    );
    expect(t.getSize(find.byKey(const Key('c'))).width, 480);
    expect(t.getCenter(find.byKey(const Key('c'))).dx, 720);
  });

  testWidgets('colonne de lecture : pleine largeur sur téléphone', (t) async {
    await _taille(t, 390, 844);
    await t.pumpWidget(
      const MaterialApp(
        home: ColonneLecture(child: SizedBox.expand(key: Key('c'))),
      ),
    );
    expect(t.getSize(find.byKey(const Key('c'))).width, 390);
  });
}
