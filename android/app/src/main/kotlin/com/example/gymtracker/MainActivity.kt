package com.example.gymtracker

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var atlasRenderer: AtlasRenderer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        atlasRenderer = AtlasRenderer(applicationContext, flutterEngine).also { it.register() }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        atlasRenderer?.close()
        atlasRenderer = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
