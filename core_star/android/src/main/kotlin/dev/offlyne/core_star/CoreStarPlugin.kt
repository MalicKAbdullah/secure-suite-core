package dev.offlyne.core_star

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel

/** Tells Dart where Android keeps files that are never backed up. */
class CoreStarPlugin : FlutterPlugin {
    private var channel: MethodChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "core_star").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "noBackupDirectory" -> result.success(context.noBackupFilesDir.absolutePath)
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }
}
