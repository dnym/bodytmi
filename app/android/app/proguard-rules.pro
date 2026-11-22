# google_mlkit_text_recognition references every script's recognizer
# options, but only the Latin model is bundled (the others are compileOnly
# in the plugin). The app only ever asks for Latin, so the missing classes
# are never loaded.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
