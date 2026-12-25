# R8 (version publiée, lot 6). Les greffons Flutter fournissent leurs propres
# règles ; on ne garde ici que le code de l'app appelé par Flutter.
-keep class com.yaya.financestricte.finance_stricte.MainActivity { *; }

# Aucune trace de journal Android dans la version publiée (MASVS-STORAGE-2).
-assumenosideeffects class android.util.Log {
    public static int v(...);
    public static int d(...);
    public static int i(...);
    public static int w(...);
    public static int e(...);
}
