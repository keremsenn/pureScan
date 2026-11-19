package com.purescan.pure_scan

import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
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
}
