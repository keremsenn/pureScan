package com.purescan.pure_scan

import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import com.purescan.pure_scan.redaction.PdfBoxRedactor
import com.purescan.pure_scan.redaction.UnsupportedPageException
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingScan: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PDFBoxResourceLoader.init(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "purescan/scanner")
            .setMethodCallHandler { call, result ->
                if (call.method != "scan") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                startScanner(call.argument<Int>("maxPages") ?: 1, result)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "purescan/pdfbox")
            .setMethodCallHandler { call, result ->
                if (call.method != "redact") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val input = call.argument<String>("input")!!
                val output = call.argument<String>("output")!!
                val password = call.argument<String>("password")
                val order = call.argument<List<Int>>("order")!!
                val margin = (call.argument<Double>("margin") ?: 2.0).toFloat()
                val rawRects = call.argument<Map<String, List<List<Double>>>>("rects") ?: emptyMap()
                val rects = rawRects.entries.associate { (k, v) ->
                    k.toInt() to v.map { r -> FloatArray(4) { i -> r[i].toFloat() } }
                }
                worker.execute {
                    val reply: Map<String, Any?> = try {
                        val outcome = PdfBoxRedactor.redact(File(input), File(output), password, order, rects, margin)
                        mapOf(
                            "ok" to outcome.unsupportedPages.isEmpty(),
                            "unsupported" to outcome.unsupportedPages.mapKeys { it.key.toString() },
                        )
                    } catch (e: UnsupportedPageException) {
                        mapOf("ok" to false, "error" to e.reason)
                    } catch (e: Exception) {
                        mapOf("ok" to false, "error" to (e.javaClass.simpleName))
                    }
                    main.post { result.success(reply) }
                }
            }
    }

    private fun startScanner(maxPages: Int, result: MethodChannel.Result) {
        if (pendingScan != null) {
            result.error("busy", null, null)
            return
        }
        val options = GmsDocumentScannerOptions.Builder()
            .setGalleryImportAllowed(false)
            .setPageLimit(maxPages.coerceAtLeast(1))
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_BASE_WITH_FILTER)
            .build()
        GmsDocumentScanning.getClient(options).getStartScanIntent(this)
            .addOnSuccessListener { sender ->
                pendingScan = result
                try {
                    startIntentSenderForResult(sender, SCAN_REQUEST, null, 0, 0, 0)
                } catch (e: Exception) {
                    pendingScan = null
                    result.success(mapOf("available" to false))
                }
            }
            .addOnFailureListener { result.success(mapOf("available" to false)) }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SCAN_REQUEST) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingScan ?: return
        pendingScan = null
        val pages = if (resultCode == RESULT_OK) {
            GmsDocumentScanningResult.fromActivityResultIntent(data)?.pages.orEmpty()
        } else {
            emptyList()
        }
        result.success(
            mapOf("available" to true, "paths" to pages.mapNotNull { it.imageUri.path }),
        )
    }

    private companion object {
        const val SCAN_REQUEST = 4107
    }
}
