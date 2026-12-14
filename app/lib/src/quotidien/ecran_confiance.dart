import 'dart:math';

import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../fournisseurs.dart';
import '../widgets/mise_en_page.dart';
import 'finances.dart';
import 'libelles.dart';

/// Personne de confiance (R4, Q12, Q13) : enrôlement TOTP par QR code sur
/// le téléphone du proche, vérifié hors-ligne. Le secret reste dans le
/// stockage sécurisé de cet appareil (hors sauvegarde, lot 3).
class EcranConfiance extends ConsumerStatefulWidget {
  const EcranConfiance({super.key});

  @override
  ConsumerState<EcranConfiance> createState() => _EcranConfianceState();
}

class _EcranConfianceState extends ConsumerState<EcranConfiance> {
  final _nom = TextEditingController();
  final _code = TextEditingController();
  final _codeAncienne = TextEditingController();
  final _motif = TextEditingController();

  /// Enrôlement en cours : identifiant et secret (20 octets, RFC 4226).
  String? _id;
  List<int>? _secret;
  bool _occupe = false;

  @override
  void dispose() {
    _nom.dispose();
    _code.dispose();
    _codeAncienne.dispose();
    _motif.dispose();
    final id = _id;
    // Enrôlement abandonné : le secret ne sert à rien, on l'efface.
    if (id != null) {
      ref.read(coffreClesProvider).supprimer(VerificateurTotp.cleSecret(id));
    }
    super.dispose();
  }

  Future<void> _commencer() async {
    if (_nom.text.trim().isEmpty) {
      signaler(context, CodeRefus.nomVide.libelle, erreur: true);
      return;
    }
    final r = Random.secure();
    final secret = [for (var i = 0; i < 20; i++) r.nextInt(256)];
    final id = nouvelId();
    await ref
        .read(coffreClesProvider)
        .ecrire(
          VerificateurTotp.cleSecret(id),
          secret.map((o) => o.toRadixString(16).padLeft(2, '0')).join(),
        );
    setState(() {
      _id = id;
      _secret = secret;
    });
  }

  Future<void> _confirmer({required bool remplacement}) async {
    setState(() => _occupe = true);
    final ancienne = _codeAncienne.text.trim();
    final r = await envoyer(
      context,
      ref,
      remplacement
          ? RemplacerPersonneDeConfiance(
              id: _id!,
              nom: _nom.text,
              codeNouvelle: _code.text.trim(),
              codeAncienne: ancienne.isEmpty ? null : ancienne,
              motif: _motif.text,
            )
          : DesignerPersonneDeConfiance(
              id: _id!,
              nom: _nom.text,
              code: _code.text.trim(),
            ),
    );
    if (!mounted) return;
    setState(() => _occupe = false);
    if (r != null) {
      _id = null; // le secret est désormais utilisé
      signaler(context, 'Personne de confiance enregistrée.');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(etatFinancesProvider)!;
    final jour = aujourdhui(ref);
    final active = e.personneActive(jour);
    final attente = e.remplacementEnAttente(jour);
    final remplacement = active != null;
    final secret = _secret;
    return Scaffold(
      appBar: AppBar(title: const Text('Personne de confiance')),
      body: ColonneLecture(
        largeurMax: LargeurContenu.formulaire,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (active != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.verified_user),
                title: Text(active.nom),
                subtitle: Text(
                  'Active depuis le ${formaterJour(active.effet)}. Son code '
                  'autorise les déblocages et la réinitialisation du code '
                  'd’accès.',
                ),
              )
            else
              const Text(
                'Sans personne de confiance, seule l’urgence (une par '
                'trimestre) peut débloquer, et un code d’accès oublié ne se '
                'réinitialise pas.',
              ),
            if (attente != null)
              Text(
                'Remplacement par ${attente.nom} le '
                '${formaterJour(attente.effet)}.',
              ),
            if (attente == null) ...[
              const Divider(height: 32),
              Text(
                remplacement ? 'Remplacer' : 'Désigner',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              TextField(
                controller: _nom,
                enabled: secret == null,
                decoration: const InputDecoration(labelText: 'Nom du proche'),
              ),
              if (secret == null) ...[
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _commencer,
                  child: const Text('Afficher le QR code'),
                ),
              ] else ...[
                const SizedBox(height: 12),
                const Text(
                  'Sur le téléphone du proche, ouvrez une application '
                  'd’authentification et scannez ce code, ou saisissez la '
                  'clé.',
                ),
                const SizedBox(height: 12),
                Center(
                  child: CodeQr(
                    donnees: uriTotp(_nom.text.trim(), secret),
                    taille: 220,
                  ),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  base32(secret),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
                const SizedBox(height: 12),
                _champCode(_code, 'Code affiché sur son téléphone'),
                if (remplacement) ...[
                  _champCode(
                    _codeAncienne,
                    'Code de ${active.nom} (recommandé)',
                  ),
                  const Text(
                    'Avec son code : effet dans 7 jours. Sans son code : '
                    'urgence du trimestre consommée, effet dans 30 jours, '
                    'motif obligatoire.',
                  ),
                  TextField(
                    controller: _motif,
                    decoration: const InputDecoration(
                      labelText: 'Motif (sans son code)',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _occupe
                      ? null
                      : () => _confirmer(remplacement: remplacement),
                  child: const Text('Confirmer'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _champCode(TextEditingController c, String libelle) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    maxLength: 6,
    autocorrect: false,
    enableSuggestions: false,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(labelText: libelle),
  );
}

/// Clé TOTP en base32 (RFC 4648, sans bourrage), par groupes de 4.
String base32(List<int> octets) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  final b = StringBuffer();
  var tampon = 0;
  var bits = 0;
  for (final o in octets) {
    tampon = (tampon << 8) | o;
    bits += 8;
    while (bits >= 5) {
      b.write(alphabet[(tampon >> (bits - 5)) & 31]);
      bits -= 5;
    }
  }
  if (bits > 0) b.write(alphabet[(tampon << (5 - bits)) & 31]);
  final s = b.toString();
  return [
    for (var i = 0; i < s.length; i += 4) s.substring(i, min(i + 4, s.length)),
  ].join(' ');
}

/// URI d'enrôlement lue par les applications d'authentification.
String uriTotp(String nom, List<int> secret) {
  final emetteur = Uri.encodeComponent('Finance stricte');
  final compte = Uri.encodeComponent(nom.isEmpty ? 'Confiance' : nom);
  final cle = base32(secret).replaceAll(' ', '');
  return 'otpauth://totp/$emetteur:$compte?secret=$cle&issuer=$emetteur'
      '&algorithm=SHA1&digits=6&period=${VerificateurTotp.pasSecondes}';
}

/// QR code dessiné localement (aucun service en ligne).
class CodeQr extends StatelessWidget {
  const CodeQr({required this.donnees, this.taille = 200, super.key});

  final String donnees;
  final double taille;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'QR code d’enrôlement',
    child: Container(
      color: Colors.white,
      padding: const EdgeInsets.all(12),
      child: CustomPaint(
        size: Size.square(taille),
        painter: _PeintreQr(
          QrImage(QrCode(payload: QrPayload.fromString(donnees))),
        ),
      ),
    ),
  );
}

class _PeintreQr extends CustomPainter {
  _PeintreQr(this.image);

  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final n = image.moduleCount;
    final pas = size.width / n;
    final noir = Paint()..color = Colors.black;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(Rect.fromLTWH(x * pas, y * pas, pas, pas), noir);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PeintreQr ancien) => ancien.image != image;
}
