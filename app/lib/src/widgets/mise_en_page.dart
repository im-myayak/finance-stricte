import 'package:material_ui/material_ui.dart';

/// Classes de largeur de fenêtre (Material 3) : téléphone, tablette ou
/// petite fenêtre, ordinateur.
enum Largeur {
  compacte,
  moyenne,
  etendue;

  static const double seuilMoyenne = 600;
  static const double seuilEtendue = 1024;

  static Largeur pour(double largeur) => largeur < seuilMoyenne
      ? compacte
      : largeur < seuilEtendue
      ? moyenne
      : etendue;

  static Largeur de(BuildContext context) =>
      pour(MediaQuery.sizeOf(context).width);
}

/// Largeurs de lecture : au-delà, une ligne de texte ou un formulaire
/// devient pénible à suivre sur grand écran.
abstract final class LargeurContenu {
  /// Code, mots de passe, choix simples.
  static const double formulaire = 480;

  /// Listes et réglages.
  static const double liste = 720;
}

/// Centre [child] et limite sa largeur à [largeurMax]. Sur téléphone,
/// sans effet : le contenu prend toute la largeur.
class ColonneLecture extends StatelessWidget {
  const ColonneLecture({
    required this.child,
    this.largeurMax = LargeurContenu.liste,
    super.key,
  });

  final Widget child;
  final double largeurMax;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: largeurMax),
      child: child,
    ),
  );
}

/// Destination de la navigation principale.
class Destination {
  const Destination({
    required this.libelle,
    required this.icone,
    required this.iconeActive,
  });

  final String libelle;
  final IconData icone;
  final IconData iconeActive;
}

/// Navigation principale adaptée à la largeur :
/// - compacte : barre en bas (pouce) ;
/// - moyenne : rail à gauche, icônes et libellés ;
/// - étendue : rail déployé.
///
/// Avec une seule destination, pas de navigation : seulement le contenu.
class CadreAdaptatif extends StatelessWidget {
  const CadreAdaptatif({
    required this.destinations,
    required this.selection,
    required this.onSelection,
    required this.body,
    this.appBar,
    super.key,
  });

  final List<Destination> destinations;
  final int selection;
  final ValueChanged<int> onSelection;
  final Widget body;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) {
    final largeur = Largeur.de(context);
    if (destinations.length < 2) return Scaffold(appBar: appBar, body: body);
    if (largeur == Largeur.compacte) {
      return Scaffold(
        appBar: appBar,
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: selection,
          onDestinationSelected: onSelection,
          destinations: [
            for (final d in destinations)
              NavigationDestination(
                icon: Icon(d.icone),
                selectedIcon: Icon(d.iconeActive),
                label: d.libelle,
              ),
          ],
        ),
      );
    }
    final etendue = largeur == Largeur.etendue;
    return Scaffold(
      appBar: appBar,
      body: Row(
        children: [
          SafeArea(
            child: NavigationRail(
              extended: etendue,
              labelType: etendue
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              selectedIndex: selection,
              onDestinationSelected: onSelection,
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icone),
                    selectedIcon: Icon(d.iconeActive),
                    label: Text(d.libelle),
                  ),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ],
      ),
    );
  }
}
