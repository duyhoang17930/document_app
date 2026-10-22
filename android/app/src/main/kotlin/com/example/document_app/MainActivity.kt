package com.example.document_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var wordPdf: WordPdfChannel? = null
    private var wordOutput: WordOutputChannel? = null
    private var wordKeyboard: WordKeyboardChannel? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        wordPdf = WordPdfChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        wordOutput = WordOutputChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        wordKeyboard = WordKeyboardChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }
    override fun onDestroy() {
        wordPdf?.dispose(); wordPdf = null
        wordKeyboard?.dispose(); wordKeyboard = null
        super.onDestroy()
    }
}
