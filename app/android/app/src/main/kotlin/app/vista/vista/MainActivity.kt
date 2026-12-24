package app.vista.vista

import android.app.ActivityManager
import android.app.PictureInPictureParams
import android.app.UiModeManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.StatFs
import android.util.Rational
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.inputmethod.EditorInfo
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.android.TransparencyMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    /** Il player è aperto: premendo Home si passa al Picture-in-Picture. */
    private var autoPip = false

    private var tvPlayers: TvPlayers? = null

    private fun isTv(): Boolean {
        val ui = getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
        return ui.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
    }

    override fun getTransparencyMode(): TransparencyMode =
        if (isTv()) TransparencyMode.transparent else super.getTransparencyMode()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val engine = flutterEngine
        if (!isTv() || engine == null) return
        findViewById<FlutterView>(FLUTTER_VIEW_ID)?.let {
            TvKeyboard(it, MethodChannel(engine.dartExecutor.binaryMessenger, "vista/keyboard"))
        }
    }

    override fun onStop() {
        super.onStop()
        tvPlayers?.sleep()
    }

    override fun onStart() {
        super.onStart()
        tvPlayers?.wake()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        tvPlayers?.release()
        tvPlayers = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vista/device")
        channel = ch
        if (isTv()) {
            tvPlayers = TvPlayers(
                this,
                MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vista/tv_player"),
            )
        }
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                // Dice a Flutter se gira su una TV: interfaccia da telecomando.
                "isTv" -> {
                    result.success(isTv())
                }
                "hardware" -> {
                    val info = ActivityManager.MemoryInfo()
                    (getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager)
                        .getMemoryInfo(info)
                    result.success(
                        mapOf(
                            "memory" to (info.totalMem shr 20).toInt(),
                            "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: ""),
                            "sdk" to Build.VERSION.SDK_INT,
                        )
                    )
                }
                // Apre la prima app installata dell'elenco (sulla TV
                // l'ingresso Leanback). Restituisce false se nessuna c'è.
                "openApp" -> {
                    val packages = call.argument<List<String>>("packages") ?: emptyList()
                    var opened = false
                    for (p in packages) {
                        val intent = packageManager.getLeanbackLaunchIntentForPackage(p)
                            ?: packageManager.getLaunchIntentForPackage(p)
                        if (intent != null) {
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            opened = true
                            break
                        }
                    }
                    result.success(opened)
                }
                // Apre un flusso in un altro player (VLC, MX Player…).
                "openVideo" -> {
                    val url = call.argument<String>("url") ?: ""
                    val title = call.argument<String>("title") ?: ""
                    val view = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(Uri.parse(url), "video/*")
                        putExtra("title", title)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    try {
                        startActivity(Intent.createChooser(view, "Apri con"))
                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        result.success(false)
                    }
                }
                // Apre l'installatore di Android con l'APK scaricato.
                "installApk" -> {
                    try {
                        val uri = FileProvider.getUriForFile(
                            this, "$packageName.update", File(call.argument<String>("path")!!)
                        )
                        startActivity(Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        })
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("install", null, null)
                    }
                }
                // Spazio libero (byte) dove finiscono le registrazioni.
                "freeSpace" -> {
                    val path = call.argument<String>("path") ?: filesDir.path
                    result.success(
                        try {
                            StatFs(path).availableBytes
                        } catch (e: IllegalArgumentException) {
                            null
                        }
                    )
                }
                "canPip" -> result.success(canPip())
                "enterPip" -> result.success(enterPip())
                "setAutoPip" -> {
                    autoPip = call.arguments == true
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun canPip(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    private fun enterPip(): Boolean {
        if (!canPip()) return false
        return try {
            enterPictureInPictureMode(
                PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build()
            )
        } catch (e: IllegalStateException) {
            false
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (autoPip) enterPip()
    }

    override fun onPictureInPictureModeChanged(inPip: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(inPip, newConfig)
        channel?.invokeMethod("pipChanged", inPip)
    }
}

/**
 * Prende il focus al posto di Flutter e dice ad Android se si sta scrivendo.
 *
 * Le TV con poca memoria collegano la tastiera a schermo solo a una vista che
 * si dichiara campo di testo: quella di Flutter non lo fa mai, e la tastiera
 * non riceve i tasti del telecomando.
 *
 * shortcut: serve finché il Flutter stabile non ha flutter#193074, poi resta
 * solo l'avviso di tastiera aperta e chiusa.
 */
private class TvKeyboard(
    private val flutter: FlutterView,
    private val channel: MethodChannel,
) : View(flutter.context) {
    private var typing = false
    private val closed = Runnable { channel.invokeMethod("open", false) }

    init {
        isFocusable = true
        isFocusableInTouchMode = true
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        flutter.addView(this, 1, 1)
        flutter.descendantFocusability = ViewGroup.FOCUS_AFTER_DESCENDANTS
        requestFocus()
        val tells = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
        if (tells) {
            rootView.setOnApplyWindowInsetsListener { v, insets ->
                open(insets.isVisible(WindowInsets.Type.ime()))
                v.onApplyWindowInsets(insets)
            }
        }
        channel.setMethodCallHandler { call, result ->
            typing = call.arguments == true
            if (!tells) open(typing)
            result.success(null)
        }
    }

    /** Passando da un campo al successivo si chiude e si riapre: non conta. */
    private fun open(on: Boolean) {
        removeCallbacks(closed)
        if (on) channel.invokeMethod("open", true) else postDelayed(closed, 300)
    }

    override fun onCheckIsTextEditor() = typing

    override fun onCreateInputConnection(outAttrs: EditorInfo) =
        flutter.onCreateInputConnection(outAttrs)

    override fun checkInputConnectionProxy(view: View) = view === flutter
}
