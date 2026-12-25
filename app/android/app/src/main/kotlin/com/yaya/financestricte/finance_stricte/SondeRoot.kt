package com.yaya.financestricte.finance_stricte

import android.content.pm.PackageManager
import android.os.Build
import java.io.File

/**
 * Q21 : détection root sans bibliothèque tierce ni réseau (ADR 0015).
 *
 * Contournable par un attaquant déterminé (Magisk DenyList, Zygisk) : ce
 * n'est pas un MAS-R complet. Renvoie les noms de `IndiceCompromission`
 * côté Dart ; la liste vide signifie « rien de suspect ».
 */
class SondeRoot(private val paquets: PackageManager) {

    fun indices(): List<String> {
        val indices = linkedSetOf<String>()
        try {
            if (CHEMINS_SU.any { File(it).exists() }) indices += "binaireSu"
            if (PAQUETS_ROOT.any(::estInstalle)) indices += "applicationRoot"
            if (Build.TAGS?.contains("test-keys") == true) indices += "cleDeTest"
            if (systemeEnEcriture()) indices += "systemeModifiable"
            if (injectionChargee()) indices += "outilInjection"
        } catch (e: Exception) {
            // Refus par défaut : une sonde en échec compte comme un indice.
            indices += "erreurSonde"
        }
        return indices.toList()
    }

    private fun estInstalle(paquet: String): Boolean = try {
        paquets.getPackageInfo(paquet, 0)
        true
    } catch (e: PackageManager.NameNotFoundException) {
        false
    }

    /** `/system` ou `/` remonté en lecture-écriture. */
    private fun systemeEnEcriture(): Boolean {
        val montages = File("/proc/mounts")
        if (!montages.canRead()) return false
        return montages.readLines().any { ligne ->
            val champs = ligne.split(" ")
            champs.size >= 4 &&
                (champs[1] == "/system" || champs[1] == "/") &&
                champs[3].split(",").contains("rw")
        }
    }

    /** Frida, Xposed / LSPosed ou Substrate chargés dans le processus. */
    private fun injectionChargee(): Boolean {
        val carte = File("/proc/self/maps")
        if (!carte.canRead()) return false
        return carte.useLines { lignes ->
            lignes.any { l -> BIBLIOTHEQUES_INJECTION.any { l.contains(it, ignoreCase = true) } }
        }
    }

    private companion object {
        val CHEMINS_SU = listOf(
            "/system/bin/su", "/system/xbin/su", "/sbin/su", "/su/bin/su",
            "/system/sd/xbin/su", "/system/bin/failsafe/su", "/data/local/su",
            "/data/local/bin/su", "/data/local/xbin/su", "/debug_ramdisk/su",
            "/sbin/.magisk", "/data/adb/magisk", "/data/adb/ksu", "/data/adb/ap",
        )

        // Déclarés dans <queries> du manifeste (visibilité des paquets, Android 11+).
        val PAQUETS_ROOT = listOf(
            "com.topjohnwu.magisk", "io.github.huskydg.magisk",
            "me.weishu.kernelsu", "me.bmax.apatch", "eu.chainfire.supersu",
            "com.koushikdutta.superuser", "com.noshufou.android.su",
            "com.kingroot.kinguser", "de.robv.android.xposed.installer",
            "org.lsposed.manager",
        )

        val BIBLIOTHEQUES_INJECTION = listOf(
            "frida", "gum-js-loop", "xposed", "lsposed", "substrate",
        )
    }
}
