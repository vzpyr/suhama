package com.vzpyr.suhama

import android.content.res.Configuration
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    private var channels: SuhamaPlatformChannels? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        active = this
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channels = SuhamaPlatformChannels(this).also { it.register(flutterEngine) }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        channels?.onUserLeaveHint()
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channels?.onPictureInPictureModeChanged(isInPictureInPictureMode)
    }

    fun handlePipAction(action: String) {
        channels?.onPipAction(action)
    }

    override fun onDestroy() {
        if (active === this) {
            active = null
        }
        channels?.dispose()
        super.onDestroy()
    }

    companion object {
        var active: MainActivity? = null
    }
}
