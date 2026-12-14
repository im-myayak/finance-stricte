// Calcul lourd hors du fil de l'écran quand la plateforme le permet.
export 'calcul_lourd_isolat.dart'
    if (dart.library.js_interop) 'calcul_lourd_web.dart';
