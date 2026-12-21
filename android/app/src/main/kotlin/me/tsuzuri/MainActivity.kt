package me.tsuzuri

import android.view.ContextThemeWrapper
import androidx.appcompat.R as AppCompatR
import com.google.android.material.R as MaterialR
import com.google.android.material.color.DynamicColors
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "me.tsuzuri/theme")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getColorSchemes" -> result.success(getColorSchemes())
                    else -> result.notImplemented()
                }
            }
    }

    private fun getColorSchemes(): Map<String, Any?>? {
        if (!DynamicColors.isDynamicColorAvailable()) {
            return null
        }
        return mapOf(
            "light" to resolveScheme(MaterialR.style.Theme_Material3Expressive_DynamicColors_Light),
            "dark" to resolveScheme(MaterialR.style.Theme_Material3Expressive_DynamicColors_Dark),
        )
    }

    private fun resolveScheme(themeResId: Int): Map<String, Any?> {
        val base = ContextThemeWrapper(this, themeResId)
        val context = DynamicColors.wrapContextIfAvailable(base)
        val attributes = mapOf(
            "primary" to AppCompatR.attr.colorPrimary,
            "onPrimary" to MaterialR.attr.colorOnPrimary,
            "primaryContainer" to MaterialR.attr.colorPrimaryContainer,
            "onPrimaryContainer" to MaterialR.attr.colorOnPrimaryContainer,
            "primaryFixed" to MaterialR.attr.colorPrimaryFixed,
            "primaryFixedDim" to MaterialR.attr.colorPrimaryFixedDim,
            "onPrimaryFixed" to MaterialR.attr.colorOnPrimaryFixed,
            "onPrimaryFixedVariant" to MaterialR.attr.colorOnPrimaryFixedVariant,
            "secondary" to MaterialR.attr.colorSecondary,
            "onSecondary" to MaterialR.attr.colorOnSecondary,
            "secondaryContainer" to MaterialR.attr.colorSecondaryContainer,
            "onSecondaryContainer" to MaterialR.attr.colorOnSecondaryContainer,
            "secondaryFixed" to MaterialR.attr.colorSecondaryFixed,
            "secondaryFixedDim" to MaterialR.attr.colorSecondaryFixedDim,
            "onSecondaryFixed" to MaterialR.attr.colorOnSecondaryFixed,
            "onSecondaryFixedVariant" to MaterialR.attr.colorOnSecondaryFixedVariant,
            "tertiary" to MaterialR.attr.colorTertiary,
            "onTertiary" to MaterialR.attr.colorOnTertiary,
            "tertiaryContainer" to MaterialR.attr.colorTertiaryContainer,
            "onTertiaryContainer" to MaterialR.attr.colorOnTertiaryContainer,
            "tertiaryFixed" to MaterialR.attr.colorTertiaryFixed,
            "tertiaryFixedDim" to MaterialR.attr.colorTertiaryFixedDim,
            "onTertiaryFixed" to MaterialR.attr.colorOnTertiaryFixed,
            "onTertiaryFixedVariant" to MaterialR.attr.colorOnTertiaryFixedVariant,
            "error" to AppCompatR.attr.colorError,
            "onError" to MaterialR.attr.colorOnError,
            "errorContainer" to MaterialR.attr.colorErrorContainer,
            "onErrorContainer" to MaterialR.attr.colorOnErrorContainer,
            "surface" to MaterialR.attr.colorSurface,
            "onSurface" to MaterialR.attr.colorOnSurface,
            "surfaceDim" to MaterialR.attr.colorSurfaceDim,
            "surfaceBright" to MaterialR.attr.colorSurfaceBright,
            "surfaceContainerLowest" to MaterialR.attr.colorSurfaceContainerLowest,
            "surfaceContainerLow" to MaterialR.attr.colorSurfaceContainerLow,
            "surfaceContainer" to MaterialR.attr.colorSurfaceContainer,
            "surfaceContainerHigh" to MaterialR.attr.colorSurfaceContainerHigh,
            "surfaceContainerHighest" to MaterialR.attr.colorSurfaceContainerHighest,
            "onSurfaceVariant" to MaterialR.attr.colorOnSurfaceVariant,
            "outline" to MaterialR.attr.colorOutline,
            "outlineVariant" to MaterialR.attr.colorOutlineVariant,
            "inverseSurface" to MaterialR.attr.colorSurfaceInverse,
            "onInverseSurface" to MaterialR.attr.colorOnSurfaceInverse,
            "inversePrimary" to MaterialR.attr.colorPrimaryInverse,
            "surfaceVariant" to MaterialR.attr.colorSurfaceVariant,
        )
        val keys = attributes.keys.toList()
        val ids = keys.map { attributes.getValue(it) }.toIntArray()
        val array = context.obtainStyledAttributes(ids)
        val values = mutableMapOf<String, Any?>()
        try {
            for (index in keys.indices) {
                val color = array.getColor(index, 0)
                values[keys[index]] = color.toLong() and 0xFFFFFFFFL
            }
        } finally {
            array.recycle()
        }
        val primary = values["primary"]
        values["shadow"] = 0xFF000000L
        values["scrim"] = 0xFF000000L
        values["surfaceTint"] = primary
        return values
    }
}
