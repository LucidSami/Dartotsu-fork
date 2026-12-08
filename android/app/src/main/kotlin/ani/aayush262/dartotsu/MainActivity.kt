package ani.aayush262.dartotsu

import android.os.Build
import android.os.Bundle
import androidx.appcompat.app.AppCompatDelegate
import ani.aayush262.dartotsu.player.DartotsuExoPlayerPlugin
import ani.aayush262.dartotsu.torrent.TorrentForegroundService
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(NativeLogger())
        flutterEngine.plugins.add(DartotsuExoPlayerPlugin())
        TorrentForegroundService.registerChannel(flutterEngine, applicationContext)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        CrashHandler.init(this)
        AppCompatDelegate.setCompatVectorFromResourcesEnabled(true)
        super.onCreate(savedInstanceState)
        configureAdaptiveLtpo()
    }

    override fun onResume() {
        super.onResume()
        configureAdaptiveLtpo()
    }

    private fun configureAdaptiveLtpo() {
        try {
            val w = window ?: return
            val attrs = w.attributes
            var changed = false
            if (attrs.preferredDisplayModeId != 0) {
                attrs.preferredDisplayModeId = 0
                changed = true
            }
            if (attrs.preferredRefreshRate != 0f) {
                attrs.preferredRefreshRate = 0f
                changed = true
            }
            if (changed) {
                w.attributes = attrs
            }
            if (Build.VERSION.SDK_INT >= 34) {
                try {
                    // Use reflective lookup safely if compiled against < 35, or direct API 34+ call.
                    val method = w.javaClass.getMethod("setFrameRateBoostOnTouchEnabled", Boolean::class.javaPrimitiveType)
                    method.invoke(w, true)
                } catch (_: Throwable) {}
            }
        } catch (_: Throwable) {}
    }
}
