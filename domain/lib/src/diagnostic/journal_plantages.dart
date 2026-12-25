import 'dart:convert';

/// Q22 : plantages journalisés sur le téléphone seulement, sans montants,
/// exportables à la main. Aucun outil tiers, aucun envoi réseau.
///
/// Un rapport ne garde que ce qui sert au diagnostic sans rien révéler :
/// le type de l'erreur, son message avec chiffres et textes entre
/// guillemets masqués, et les cadres de pile réduits à « fonction
/// (fichier:ligne:colonne) ».
final class RapportPlantage {
  const RapportPlantage({
    required this.instant,
    required this.origine,
    required this.type,
    required this.message,
    required this.pile,
  });

  /// Rapport nettoyé de [erreur]. [origine] : `flutter`, `plateforme`,
  /// `zone`, etc. (identifiant de code, jamais saisi par l'utilisateur).
  factory RapportPlantage.depuis(
    Object erreur,
    StackTrace? pile, {
    required DateTime instant,
    required String origine,
  }) => RapportPlantage(
    instant: instant.toUtc(),
    origine: _identifiant(origine),
    type: _identifiant(erreur.runtimeType.toString()),
    message: masquer(_texteSur(erreur)),
    pile: nettoyerPile(pile?.toString() ?? ''),
  );

  factory RapportPlantage.depuisJson(Map<String, Object?> j) => RapportPlantage(
    instant: DateTime.parse(j['instant']! as String),
    origine: _identifiant(j['origine']! as String),
    type: _identifiant(j['type']! as String),
    message: masquer(j['message']! as String),
    pile: [for (final c in j['pile']! as List) nettoyerCadre(c as String)]
        .whereType<String>()
        .toList(),
  );

  final DateTime instant;
  final String origine;
  final String type;
  final String message;
  final List<String> pile;

  static const int longueurMessageMax = 300;
  static const int cadresMax = 40;

  Map<String, Object?> versJson() => {
    'instant': instant.toIso8601String(),
    'origine': origine,
    'type': type,
    'message': message,
    'pile': pile,
  };

  /// Masque tout chiffre (montant, téléphone, date, identifiant) et tout
  /// texte entre guillemets (nom de compte, motif, catégorie).
  static String masquer(String texte) {
    var t = texte
        .replaceAll(RegExp(r'"[^"\n]*"'), '"…"')
        .replaceAll(RegExp(r"'[^'\n]*'"), "'…'")
        .replaceAll(RegExp(r'[«“‘][^»”’\n]*[»”’]'), '«…»')
        .replaceAll(RegExp(r'\p{Nd}+', unicode: true), '#')
        .replaceAll(RegExp(r'#([\s\u00A0\u202F.,_-]*#)+'), '#')
        .replaceAll(RegExp(r'[\r\n\t]+'), ' ');
    if (t.length > longueurMessageMax) {
      t = '${t.substring(0, longueurMessageMax)}…';
    }
    return t;
  }

  /// Cadres « fonction (package:…/fichier.dart:ligne:colonne) » seulement ;
  /// tout le reste de la trace est écarté.
  static List<String> nettoyerPile(String trace) => trace
      .split('\n')
      .map(nettoyerCadre)
      .whereType<String>()
      .take(cadresMax)
      .toList();

  static final _cadre = RegExp(
    r'^#\d+\s+(\S.{0,200}?)\s+\(((?:package|dart|file):[^\s()]+?)(?::(\d+))?(?::(\d+))?\)$',
  );
  static final _membre = RegExp(r'^[A-Za-z0-9_$.<>\[\] ]+$');
  static final _uri = RegExp(r'^(?:package|dart|file):[A-Za-z0-9_./\-]+$');

  /// Pile d'une version obscurcie (`--split-debug-info`) : adresses et
  /// en-tête nécessaires à `flutter symbolize`, rien d'autre.
  static final _obscurci = [
    RegExp(r'^\*\*\* \*\*\* \*\*\*$'),
    RegExp(r"^build_id: '[0-9a-f]{1,64}'$"),
    RegExp(
      r'^os: [a-z]{1,16} arch: [a-z0-9_]{1,16} comp: [a-z]{1,8} sim: [a-z]{1,8}$',
    ),
    RegExp(r'^isolate_dso_base: [0-9a-f]{1,16}, vm_dso_base: [0-9a-f]{1,16}$'),
    RegExp(
      r'^isolate_instructions: [0-9a-f]{1,16}, vm_instructions: [0-9a-f]{1,16}$',
    ),
    RegExp(
      r'^#\d{1,4} abs [0-9a-f]{1,16}(?: virt [0-9a-f]{1,16})? '
      r'[A-Za-z0-9_]{1,80}\+0x[0-9a-f]{1,16}$',
    ),
  ];

  /// Cadre normalisé, ou `null` s'il n'a pas la forme attendue.
  static String? nettoyerCadre(String ligne) {
    final l = ligne.trim();
    if (l == '<asynchronous suspension>') return l;
    if (_obscurci.any((r) => r.hasMatch(l))) return l;
    final m = _cadre.firstMatch(l);
    if (m != null) {
      final membre = m.group(1)!;
      var uri = m.group(2)!;
      if (!_membre.hasMatch(membre) || !_uri.hasMatch(uri)) return null;
      // Chemin absolu de l'appareil : on ne garde que le nom du fichier.
      if (uri.startsWith('file:')) uri = 'file:${uri.split('/').last}';
      final pos = [m.group(3), m.group(4)].whereType<String>().join(':');
      return '$membre ($uri${pos.isEmpty ? '' : ':$pos'})';
    }
    // Cadre déjà normalisé (relu depuis le fichier).
    final n = RegExp(
      r'^([A-Za-z0-9_$.<>\[\] ]{1,200}) \(((?:package|dart|file):[A-Za-z0-9_./\-]+)((?::\d+){0,2})\)$',
    ).firstMatch(l);
    return n == null ? null : l;
  }

  static String _identifiant(String s) {
    final t = s.replaceAll(RegExp(r'[^A-Za-z0-9_<>,.$ ]'), '');
    return masquer(t.length > 80 ? t.substring(0, 80) : t);
  }

  static String _texteSur(Object erreur) {
    try {
      return erreur.toString();
    } on Object {
      return '';
    }
  }
}

/// Port : un petit fichier texte local (bac à sable de l'app).
abstract interface class FichierTexte {
  Future<String?> lire();
  Future<void> ecrire(String contenu);
  Future<void> effacer();
}

final class FichierTexteEnMemoire implements FichierTexte {
  String? contenu;

  @override
  Future<String?> lire() async => contenu;

  @override
  Future<void> ecrire(String c) async => contenu = c;

  @override
  Future<void> effacer() async => contenu = null;
}

/// Les [capacite] derniers plantages, une ligne JSON par rapport.
///
/// Ce n'est pas le journal R5 : rien de financier, donc vidable.
final class JournalPlantages {
  JournalPlantages(this._fichier, {this.capacite = 20});

  final FichierTexte _fichier;
  final int capacite;
  Future<void> _file = Future.value();

  /// Ajoute [rapport] ; ne lève jamais (un plantage du journal des
  /// plantages ne doit pas en provoquer un autre).
  Future<void> consigner(RapportPlantage rapport) => _enFile(() async {
    try {
      final tous = [...await _lireTout(), rapport];
      final gardes = tous.skip(
        tous.length > capacite ? tous.length - capacite : 0,
      );
      await _fichier.ecrire(
        '${gardes.map((r) => jsonEncode(r.versJson())).join('\n')}\n',
      );
    } on Object {
      // Rien : voir ci-dessus.
    }
  });

  /// Rapports du plus ancien au plus récent ; les lignes illisibles sont
  /// ignorées.
  Future<List<RapportPlantage>> lire() => _enFile(_lireTout);

  Future<void> effacer() => _enFile(_fichier.effacer);

  /// Texte à exporter à la main (fichier choisi par l'utilisateur).
  Future<String> exporter() async {
    final rapports = await lire();
    final b = StringBuffer()
      ..writeln('Finance stricte : journal des plantages')
      ..writeln('Aucun montant ni texte saisi : chiffres et citations masqués.')
      ..writeln();
    for (final r in rapports) {
      b
        ..writeln('${r.instant.toIso8601String()} [${r.origine}] ${r.type}')
        ..writeln('  ${r.message}');
      for (final c in r.pile) {
        b.writeln('    $c');
      }
      b.writeln();
    }
    return b.toString();
  }

  Future<List<RapportPlantage>> _lireTout() async {
    final texte = await _fichier.lire() ?? '';
    final rapports = <RapportPlantage>[];
    for (final ligne in const LineSplitter().convert(texte)) {
      if (ligne.trim().isEmpty) continue;
      try {
        rapports.add(
          RapportPlantage.depuisJson(jsonDecode(ligne) as Map<String, Object?>),
        );
      } on Object {
        continue;
      }
    }
    return rapports;
  }

  Future<T> _enFile<T>(Future<T> Function() f) {
    final r = _file.then((_) => f());
    _file = r.then((_) {}, onError: (_) {});
    return r;
  }
}
