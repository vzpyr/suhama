package com.vzpyr.suhama

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class PipActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_TOGGLE_PLAY) {
            MainActivity.active?.handlePipAction("togglePlay")
        }
    }

    companion object {
        const val ACTION_TOGGLE_PLAY = "com.vzpyr.suhama.action.PIP_TOGGLE_PLAY"
    }
}
