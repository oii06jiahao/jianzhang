-keepclassmembers class com.jianzhang.ledger.** {
    @android.webkit.JavascriptInterface <methods>;
}

# The Flutter OCR plugin also has optional script branches. Jianzhang requests
# Chinese only; the Latin recognizer ships with the plugin itself.
-dontwarn com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions*
-dontwarn com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions*
-dontwarn com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions*
