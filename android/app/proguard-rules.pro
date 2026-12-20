# R8 rules for the OpenEndo release build.
#
# The libraries in use (Room, kotlinx-serialization, Compose, WorkManager, DataStore, Health Connect)
# ship their own consumer rules, so this file only holds what is specific to this app.

# Keep readable stack traces in bug reports: line numbers stay, the source file name is hidden.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# kotlinx-serialization: the export/import JSON contract and the insights models are looked up through
# generated serializers. The library rules cover @Serializable classes; these two keep the companion
# lookups for classes with named companions and for objects, which the generic rules do not match.
-keepclassmembers @kotlinx.serialization.Serializable class com.endoapp.** {
    static ** Companion;
    static ** INSTANCE;
    kotlinx.serialization.KSerializer serializer(...);
}
