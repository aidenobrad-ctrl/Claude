# kotlinx.serialization
-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.**
-keepclassmembers class kotlinx.serialization.json.** { *** Companion; }
-keepclasseswithmembers class kotlinx.serialization.json.** { kotlinx.serialization.KSerializer serializer(...); }
-keep,includedescriptorclasses class com.lanefall.game.**$$serializer { *; }
-keepclassmembers class com.lanefall.game.** { *** Companion; }
-keepclasseswithmembers class com.lanefall.game.** { kotlinx.serialization.KSerializer serializer(...); }
