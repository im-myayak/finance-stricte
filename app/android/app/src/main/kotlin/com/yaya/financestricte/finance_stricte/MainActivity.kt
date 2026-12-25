package com.yaya.financestricte.finance_stricte

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity : requis par l'invite biométrique (BiometricPrompt).
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Écran masqué dans le sélecteur d'apps et captures d'écran
        // interdites (CDC « Sécurité », MASVS-PLATFORM).
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
        super.onCreate(savedInstanceState)
    }

    // Canal « finance_stricte/securite » : réglages natifs appelés depuis Dart.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "finance_stricte/securite",
        ).setMethodCallHandler { appel, resultat ->
            when (appel.method) {
                // Q21 : indices root (ADR 0015). Aucune donnée personnelle.
                "indicesIntegrite" -> resultat.success(
                    SondeRoot(packageManager).indices(),
                )
                else -> resultat.notImplemented()
            }
        }
    }
}
