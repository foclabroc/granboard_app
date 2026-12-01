package com.example.granboard_proto

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.FrameLayout
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.videoplayer.FocVideoMode
import kotlin.math.abs

class MainActivity : FlutterActivity() {
    private val isTv: Boolean
        get() = packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)

    /** Mode d'affichage demandé au démarrage (1080p sur une TV 4K). */
    private var displayNote = ""

    override fun onCreate(savedInstanceState: Bundle?) {
        if (isTv) displayNote = prefer1080p()
        super.onCreate(savedInstanceState)
        if (lowRes) scaleUp720()
    }

    // ─── Rendu en 720p sur la TV (par défaut) ───
    //
    // La petite puce graphique d'une Android TV dessine 2,25 fois moins de
    // pixels en 1280 × 720 qu'en 1920 × 1080 ; l'image est ensuite agrandie
    // à tout l'écran (étape bon marché). Pour ça : vue Flutter en
    // TextureView (qui suit l'agrandissement de la vue, contrairement à la
    // SurfaceView sur les anciens Android TV), posée en 1280 × 720 puis
    // agrandie, et densité de l'écran ramenée à 4/3 pour garder la même
    // taille d'écran côté appli (960 × 540). Pref flutter.tv_res :
    // « full » = pleine définition, sinon 720p. Lue au lancement.

    private val lowRes: Boolean
        get() = isTv && savedRes(this) != "full"

    override fun attachBaseContext(newBase: Context) {
        if (newBase.packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK) &&
            savedRes(newBase) != "full"
        ) {
            val c = Configuration(newBase.resources.configuration)
            // 1280 px pour 960 px de l'appli
            c.densityDpi = DENSITY_720P
            super.attachBaseContext(newBase.createConfigurationContext(c))
            return
        }
        super.attachBaseContext(newBase)
    }

    override fun getRenderMode(): RenderMode =
        if (lowRes) RenderMode.texture else super.getRenderMode()

    /** Vue Flutter en 1280 × 720, agrandie à la taille de l'écran. */
    private fun scaleUp720() {
        val fv = findViewById<View>(FlutterActivity.FLUTTER_VIEW_ID) ?: return
        val parent = fv.parent as? View ?: return
        fv.layoutParams = FrameLayout.LayoutParams(LOW_W, LOW_H)
        fv.pivotX = 0f
        fv.pivotY = 0f
        val apply = {
            if (parent.width > 0 && parent.height > 0) {
                fv.scaleX = parent.width / LOW_W.toFloat()
                fv.scaleY = parent.height / LOW_H.toFloat()
            }
        }
        parent.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ -> apply() }
        parent.post { apply() }
    }

    companion object {
        private const val LOW_W = 1280
        private const val LOW_H = 720
        private const val DENSITY_720P = 213 // 160 × 4/3

        private fun savedRes(c: Context): String? =
            c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.tv_res", null)
    }

    /**
     * Moteur de rendu de l'écran TV : Skia par défaut (bien plus fluide sur
     * la TCL de foclabroc), Impeller si le téléphone le demande (gardé par
     * l'écran). Lu au lancement du moteur, d'où le redémarrage de l'appli
     * quand il change.
     */
    override fun getFlutterEngineFlags(): List<String> {
        val flags = ArrayList(super.getFlutterEngineFlags() ?: emptyList())
        if (isTv && savedEngine() == "skia") flags.add("--enable-impeller=false")
        return flags
    }

    private fun savedEngine(): String =
        if (getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getString("flutter.tv_render", null) == "impeller"
        ) "impeller" else "skia"

    /**
     * TV 4K : l'appli dessinée en 1920 × 1080 (4 fois moins de pixels), la
     * TV agrandit l'image. Rien à faire si l'écran est déjà en 1080p (cas de
     * la plupart des Android TV, dont l'interface tourne en 1080p).
     */
    private fun prefer1080p(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return ""
        return try {
            @Suppress("DEPRECATION")
            val display = windowManager.defaultDisplay
            val cur = display.mode
            val big = maxOf(cur.physicalWidth, cur.physicalHeight)
            if (big <= 1920) return ""
            val target = display.supportedModes
                .filter { maxOf(it.physicalWidth, it.physicalHeight) == 1920 }
                .minByOrNull { abs(it.refreshRate - cur.refreshRate) }
                ?: return "4K (pas de mode 1080p)"
            window.attributes = window.attributes.apply {
                preferredDisplayModeId = target.modeId
            }
            "1080p (au lieu de ${cur.physicalWidth}×${cur.physicalHeight})"
        } catch (e: Exception) {
            ""
        }
    }

    /** Relance l'appli (nouveau processus : le moteur de rendu change). */
    private fun restart() {
        val intent = (packageManager.getLeanbackLaunchIntentForPackage(packageName)
            ?: packageManager.getLaunchIntentForPackage(packageName))
            ?: return
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        startActivity(intent)
        finishAffinity()
        Runtime.getRuntime().exit(0)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Détection Android TV : l'appli démarre alors en mode écran TV
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "granboard/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTv" -> result.success(isTv)
                    // Écran TV : moteur, mode d'affichage, décodeur vidéo
                    "gfxInfo" -> {
                        val m = resources.displayMetrics
                        result.success(
                            mapOf(
                                "engine" to (if (isTv && savedEngine() == "skia") "skia" else "impeller"),
                                "display" to displayNote,
                                "size" to "${m.widthPixels}×${m.heightPixels}",
                                "res" to (if (lowRes) "720" else "full"),
                            )
                        )
                    }
                    "videoSoftware" -> {
                        FocVideoMode.softwareFirst = call.arguments == true
                        result.success(null)
                    }
                    // Bouton CAST : menu « Diffuser l'écran » du téléphone
                    // (recopie vers Chromecast / Android TV / Miracast)
                    "openCast" -> result.success(openCast())
                    "restart" -> {
                        result.success(null)
                        window.decorView.postDelayed({ restart() }, 300)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Ouvre la diffusion d'écran : réglage Android standard, puis les
     *  variantes des constructeurs, puis les réglages d'affichage. */
    private fun openCast(): Boolean {
        val tries = listOf(
            Intent("android.settings.CAST_SETTINGS"),
            Intent("android.settings.WIFI_DISPLAY_SETTINGS"),
            // Samsung Smart View
            Intent().setClassName(
                "com.samsung.android.smartmirroring",
                "com.samsung.android.smartmirroring.CastingDialog"
            ),
            // Xiaomi / Redmi (MIUI, HyperOS)
            Intent("com.milink.service.ui.MiPlayActivity"),
            Intent("android.settings.DISPLAY_SETTINGS"),
        )
        for (i in tries) {
            try {
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(i)
                return true
            } catch (e: Exception) {
            }
        }
        return false
    }
}
