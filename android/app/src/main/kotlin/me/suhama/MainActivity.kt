package me.suhama

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    private var channels: SuhamaPlatformChannels? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channels = SuhamaPlatformChannels(this).also { it.register(flutterEngine) }
    }

    override fun onDestroy() {
        channels?.dispose()
        super.onDestroy()
    }
}
