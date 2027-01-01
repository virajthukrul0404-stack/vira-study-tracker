package org.example.virastudy

import io.flutter.embedding.android.FlutterActivity
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vira_study/identity")
            .setMethodCallHandler { call, result ->
                if (call.method != "headers") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    @Suppress("DEPRECATION")
                    val signature = if (Build.VERSION.SDK_INT >= 28) {
                        packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                            .signingInfo!!.apkContentsSigners.first()
                    } else {
                        packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                            .signatures!!.first()
                    }
                    // Google Cloud app restrictions require the public certificate's SHA-1.
                    val fingerprint = MessageDigest.getInstance("SHA-1").digest(signature.toByteArray())
                        .joinToString("") { "%02X".format(it) }
                    result.success(mapOf("X-Android-Package" to packageName, "X-Android-Cert" to fingerprint))
                } catch (e: Exception) {
                    result.error("CERTIFICATE", "Certificate unavailable", null)
                }
            }
    }
}
