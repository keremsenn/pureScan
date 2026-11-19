package com.purescan.pure_scan.redaction

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import com.tom_roush.pdfbox.contentstream.PDContentStream
import com.tom_roush.pdfbox.contentstream.operator.Operator
import com.tom_roush.pdfbox.cos.COSArray
import com.tom_roush.pdfbox.cos.COSBase
import com.tom_roush.pdfbox.cos.COSDictionary
import com.tom_roush.pdfbox.cos.COSFloat
import com.tom_roush.pdfbox.cos.COSName
import com.tom_roush.pdfbox.cos.COSNumber
import com.tom_roush.pdfbox.cos.COSStream
import com.tom_roush.pdfbox.cos.COSString
import com.tom_roush.pdfbox.pdfparser.PDFStreamParser
import com.tom_roush.pdfbox.pdfwriter.ContentStreamWriter
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDDocumentInformation
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.PDResources
import com.tom_roush.pdfbox.pdmodel.common.PDRectangle
import com.tom_roush.pdfbox.pdmodel.common.PDStream
import com.tom_roush.pdfbox.pdmodel.font.PDFont
import com.tom_roush.pdfbox.pdmodel.graphics.form.PDFormXObject
import com.tom_roush.pdfbox.pdmodel.graphics.image.LosslessFactory
import com.tom_roush.pdfbox.pdmodel.graphics.image.PDImageXObject
import com.tom_roush.pdfbox.util.Matrix
import java.io.ByteArrayInputStream
import java.io.File

class UnsupportedPageException(val reason: String) : Exception(reason)

data class Box(val left: Float, val bottom: Float, val right: Float, val top: Float) {
    fun intersects(o: Box) = left < o.right && right > o.left && bottom < o.top && top > o.bottom
    fun contains(o: Box, tol: Float = 0.01f) =
        o.left >= left - tol && o.right <= right + tol && o.bottom >= bottom - tol && o.top <= top + tol

    fun inflate(d: Float) = Box(left - d, bottom - d, right + d, top + d)

    companion object {
        fun ofPoints(xs: FloatArray, ys: FloatArray) = Box(xs.min(), ys.min(), xs.max(), ys.max())
    }
}

data class RedactionOutcome(val unsupportedPages: Map<Int, String>)

object PdfBoxRedactor {
    private val pageKeysToDrop = listOf("AA", "Thumb", "PieceInfo", "Metadata", "B", "Annots")

    fun redact(
        input: File,
        output: File,
        password: String?,
        pageOrder: List<Int>,
        rects: Map<Int, List<FloatArray>>,
        marginPt: Float,
    ): RedactionOutcome {
        PDDocument.load(input, password ?: "").use { src ->
            src.isAllSecurityToBeRemoved = true
            try {
                src.documentCatalog.acroForm?.flatten()
            } catch (e: Exception) {
                throw UnsupportedPageException("Form alanları düzleştirilemedi.")
            }

            val unsupported = mutableMapOf<Int, String>()
            for (index in pageOrder.toSet()) {
                if (index < 0 || index >= src.numberOfPages) throw IllegalArgumentException("Geçersiz sayfa.")
                val page = src.getPage(index)
                try {
                    val boxes = (rects[index] ?: emptyList()).map { toUserSpace(page, it).inflate(marginPt) }
                    val redactor = ContentRedactor(
                        doc = src,
                        content = page,
                        initialResources = page.resources ?: PDResources(),
                        boxes = boxes,
                        initialGs = GState(),
                        depth = 0,
                        visited = emptySet(),
                        onOwnResources = { page.resources = it },
                    )
                    redactor.run()?.let { tokens ->
                        val stream = PDStream(src)
                        stream.createOutputStream(COSName.FLATE_DECODE).use { os ->
                            ContentStreamWriter(os).writeTokens(tokens)
                        }
                        page.setContents(stream)
                    }
                    for (b in boxes) drawBlackBox(src, page, b)
                } catch (e: UnsupportedPageException) {
                    unsupported[index] = e.reason
                }
            }
            if (unsupported.isNotEmpty()) return RedactionOutcome(unsupported)

            PDDocument().use { out ->
                out.documentInformation = PDDocumentInformation()
                for (index in pageOrder) {
                    val page = src.getPage(index)
                    val resources = page.resources
                    val media = page.mediaBox
                    val crop = page.cropBox
                    val rotation = page.rotation
                    for (key in pageKeysToDrop) page.cosObject.removeItem(COSName.getPDFName(key))
                    page.resources = resources
                    page.mediaBox = media
                    page.cropBox = crop
                    page.rotation = rotation
                    out.importPage(page)
                }
                out.save(output)
            }
            return RedactionOutcome(emptyMap())
        }
    }

    fun toUserSpace(page: PDPage, r: FloatArray): Box {
        val crop: PDRectangle = page.cropBox
        val llx = crop.lowerLeftX
        val lly = crop.lowerLeftY
        val w = crop.width
        val h = crop.height
        val rot = ((page.rotation % 360) + 360) % 360
        val xs = FloatArray(4)
        val ys = FloatArray(4)
        val corners = listOf(r[0] to r[1], r[2] to r[1], r[0] to r[3], r[2] to r[3])
        corners.forEachIndexed { i, (nx, ny) ->
            when (rot) {
                90 -> { xs[i] = llx + ny * w; ys[i] = lly + nx * h }
                180 -> { xs[i] = llx + w - nx * w; ys[i] = lly + ny * h }
                270 -> { xs[i] = llx + w - ny * w; ys[i] = lly + h - nx * h }
                else -> { xs[i] = llx + nx * w; ys[i] = lly + (1 - ny) * h }
            }
        }
        return Box.ofPoints(xs, ys)
    }

    private fun drawBlackBox(doc: PDDocument, page: PDPage, b: Box) {
        PDPageContentStream(doc, page, PDPageContentStream.AppendMode.APPEND, true, true).use { cs ->
            cs.setNonStrokingColor(0f, 0f, 0f)
            cs.addRect(b.left, b.bottom, b.right - b.left, b.top - b.bottom)
            cs.fill()
        }
    }
}

private class GState(
    var ctm: Matrix = Matrix(),
    var font: PDFont? = null,
    var fontSize: Float = 0f,
    var charSpacing: Float = 0f,
    var wordSpacing: Float = 0f,
    var hScale: Float = 1f,
    var leading: Float = 0f,
    var rise: Float = 0f,
    var renderMode: Int = 0,
) {
    fun copy() = GState(ctm.clone(), font, fontSize, charSpacing, wordSpacing, hScale, leading, rise, renderMode)
}

private class Glyph(val bytes: ByteArray, val advance: Float, val removed: Boolean)

private class ContentRedactor(
    private val doc: PDDocument,
    private val content: PDContentStream,
    initialResources: PDResources,
    private val boxes: List<Box>,
    initialGs: GState,
    private val depth: Int,
    private val visited: Set<COSBase>,
    private val onOwnResources: (PDResources) -> Unit,
) {
    var resources: PDResources = initialResources
        private set
    private var ownResources = false
    private val doCounts = HashMap<COSName, Int>()
    private val replacedImages = HashMap<COSName, Int>()
    private var gs = initialGs.copy()
    private val stack = ArrayDeque<GState>()
    private var tm = Matrix()
    private var tlm = Matrix()
    private var changed = false

    private val replacements = HashMap<Int, List<Any>>()
    private val pathOps = mutableListOf<Int>()
    private val pathXs = mutableListOf<Float>()
    private val pathYs = mutableListOf<Float>()
    private var pathSegments = 0
    private var pathHasClip = false

    private companion object {
        const val MAX_SIMPLE_PATH_SEGMENTS = 12
        const val MAX_IMAGE_PIXELS = 30_000_000L
        const val MAX_FORM_DEPTH = 8
        val streamKeysToDrop = setOf("Length", "Filter", "DecodeParms", "F", "FFilter", "FDecodeParms", "DL")
    }

    fun run(): List<Any>? {
        val parser = PDFStreamParser(content)
        parser.parse()
        val tokens: List<Any> = parser.tokens
        val operandStart = IntArray(tokens.size)
        var start = 0
        for (i in tokens.indices) {
            val t = tokens[i]
            if (t is Operator) {
                operandStart[i] = start
                handle(t, tokens.subList(start, i).map { it as COSBase }, i, start)
                start = i + 1
            }
        }
        if (!changed) return null

        if (replacedImages.isNotEmpty()) ensureOwnResources()
        for ((name, replaced) in replacedImages) {
            if (replaced >= (doCounts[name] ?: 0)) {
                resources.cosObject.getCOSDictionary(COSName.XOBJECT)?.removeItem(name)
            }
        }

        val out = ArrayList<Any>(tokens.size)
        for (i in tokens.indices) {
            val t = tokens[i]
            val replacement = if (t is Operator) replacements[i] else null
            if (replacement != null) {
                repeat(i - operandStart[i]) { out.removeAt(out.size - 1) }
                out.addAll(replacement)
            } else {
                out.add(t)
            }
        }
        return out
    }

    private fun num(b: COSBase?): Float = (b as? COSNumber)?.floatValue() ?: throw UnsupportedPageException("Geçersiz sayı.")

    private fun handle(op: Operator, operands: List<COSBase>, index: Int, start: Int) {
        when (op.name) {
            "q" -> stack.addLast(gs.copy())
            "Q" -> gs = stack.removeLastOrNull() ?: gs
            "cm" -> {
                val m = Matrix(num(operands[0]), num(operands[1]), num(operands[2]), num(operands[3]), num(operands[4]), num(operands[5]))
                gs.ctm = m.multiply(gs.ctm)
            }
            "gs" -> {
                val ext = resources.getExtGState(operands.firstOrNull() as? COSName)
                val fontSetting = ext?.fontSetting
                if (fontSetting != null) {
                    gs.font = fontSetting.font
                    gs.fontSize = fontSetting.fontSize
                }
            }
            "BT" -> { tm = Matrix(); tlm = Matrix() }
            "ET" -> Unit
            "Tf" -> {
                gs.font = resources.getFont(operands[0] as COSName) ?: throw UnsupportedPageException("Yazı tipi bulunamadı.")
                gs.fontSize = num(operands[1])
            }
            "Tc" -> gs.charSpacing = num(operands[0])
            "Tw" -> gs.wordSpacing = num(operands[0])
            "Tz" -> gs.hScale = num(operands[0]) / 100f
            "TL" -> gs.leading = num(operands[0])
            "Ts" -> gs.rise = num(operands[0])
            "Tr" -> gs.renderMode = num(operands[0]).toInt()
            "Td" -> moveText(num(operands[0]), num(operands[1]))
            "TD" -> { gs.leading = -num(operands[1]); moveText(num(operands[0]), num(operands[1])) }
            "Tm" -> {
                tlm = Matrix(num(operands[0]), num(operands[1]), num(operands[2]), num(operands[3]), num(operands[4]), num(operands[5]))
                tm = tlm.clone()
            }
            "T*" -> moveText(0f, -gs.leading)
            "Tj" -> showText(listOf(operands[0]), index, prefix = emptyList())
            "TJ" -> showText((operands[0] as COSArray).toList(), index, prefix = emptyList())
            "'" -> {
                moveText(0f, -gs.leading)
                showText(listOf(operands[0]), index, prefix = listOf(Operator.getOperator("T*")))
            }
            "\"" -> {
                gs.wordSpacing = num(operands[0])
                gs.charSpacing = num(operands[1])
                moveText(0f, -gs.leading)
                showText(
                    listOf(operands[2]),
                    index,
                    prefix = listOf(operands[0], Operator.getOperator("Tw"), operands[1], Operator.getOperator("Tc"), Operator.getOperator("T*")),
                )
            }
            "m", "l" -> addPathPoints(index, floatArrayOf(num(operands[0]), num(operands[1])))
            "c" -> addPathPoints(index, operands.map { num(it) }.toFloatArray())
            "v", "y" -> addPathPoints(index, operands.map { num(it) }.toFloatArray())
            "re" -> {
                val x = num(operands[0]); val y = num(operands[1]); val w = num(operands[2]); val h = num(operands[3])
                addPathPoints(index, floatArrayOf(x, y, x + w, y, x, y + h, x + w, y + h))
            }
            "h" -> pathOps.add(index)
            "W", "W*" -> pathHasClip = true
            "S", "s", "f", "F", "f*", "B", "B*", "b", "b*" -> paintPath(index)
            "n" -> resetPath()
            "Do" -> doXObject(operands[0] as COSName, index)
            "BI" -> {
                val b = unitSquare()
                if (boxes.isNotEmpty() && intersectsAny(b)) {
                    if (boxes.any { it.contains(b) }) {
                        replacements[index] = emptyList(); changed = true
                    } else {
                        throw UnsupportedPageException("Seçilen alan satır içi bir resmin bir kısmını kapsıyor.")
                    }
                }
            }
            "sh" -> if (boxes.isNotEmpty()) throw UnsupportedPageException("Seçilen sayfada gölgeleme var.")
        }
    }

    private fun moveText(tx: Float, ty: Float) {
        tlm = Matrix.getTranslateInstance(tx, ty).multiply(tlm)
        tm = tlm.clone()
    }

    private fun unitSquare(): Box = transformBox(Matrix(), 0f, 0f, 1f, 1f, gs.ctm)

    private fun transformBox(m: Matrix, x0: Float, y0: Float, x1: Float, y1: Float, after: Matrix): Box {
        val full = m.multiply(after)
        val pts = listOf(x0 to y0, x1 to y0, x0 to y1, x1 to y1).map { (x, y) -> full.transformPoint(x, y) }
        return Box.ofPoints(pts.map { it.x }.toFloatArray(), pts.map { it.y }.toFloatArray())
    }

    private fun intersectsAny(b: Box) = boxes.any { it.intersects(b) }

    private fun showText(items: List<COSBase>, index: Int, prefix: List<Any>) {
        val font = gs.font ?: throw UnsupportedPageException("Yazı tipi seçilmeden metin yazılmış.")
        if (font.isVertical) throw UnsupportedPageException("Dikey yazı desteklenmiyor.")
        val fs = gs.fontSize
        val invisible = gs.renderMode in setOf(3, 7)
        val glyphs = ArrayList<Any>()
        var anyRemoved = false
        for (item in items) {
            when (item) {
                is COSString -> {
                    val input = ByteArrayInputStream(item.bytes)
                    val all = item.bytes
                    while (input.available() > 0) {
                        val before = all.size - input.available()
                        val code = font.readCode(input)
                        val after = all.size - input.available()
                        val bytes = all.copyOfRange(before, after)
                        val w0 = font.getDisplacement(code).x
                        val wordSp = if (bytes.size == 1 && code == 32) gs.wordSpacing else 0f
                        val advance = (w0 * fs + gs.charSpacing + wordSp) * gs.hScale
                        val box = transformBox(
                            tm,
                            0f,
                            gs.rise - 0.2f * fs,
                            w0 * fs * gs.hScale,
                            gs.rise + 0.9f * fs,
                            gs.ctm,
                        )
                        val removed = invisible || intersectsAny(box)
                        if (removed) {
                            anyRemoved = true
                            if (gs.renderMode >= 4) throw UnsupportedPageException("Kırpma amaçlı metin seçilen alanda.")
                        }
                        glyphs.add(Glyph(bytes, advance, removed))
                        tm = Matrix.getTranslateInstance(advance, 0f).multiply(tm)
                    }
                }
                is COSNumber -> {
                    val tx = -item.floatValue() / 1000f * fs * gs.hScale
                    glyphs.add(item)
                    tm = Matrix.getTranslateInstance(tx, 0f).multiply(tm)
                }
            }
        }
        if (!anyRemoved) return
        if (fs == 0f) throw UnsupportedPageException("Sıfır boyutlu yazı tipi.")
        changed = true

        val array = COSArray()
        val pending = java.io.ByteArrayOutputStream()
        var pendingNumber = 0f
        var hasPendingNumber = false
        fun flushString() {
            if (pending.size() > 0) {
                if (hasPendingNumber) { array.add(COSFloat(pendingNumber)); hasPendingNumber = false; pendingNumber = 0f }
                array.add(COSString(pending.toByteArray()))
                pending.reset()
            }
        }
        fun addNumber(n: Float) {
            flushString()
            pendingNumber += n
            hasPendingNumber = true
        }
        for (g in glyphs) {
            when (g) {
                is Glyph -> if (g.removed) {
                    addNumber(-g.advance / (fs * gs.hScale) * 1000f)
                } else {
                    if (hasPendingNumber) { array.add(COSFloat(pendingNumber)); hasPendingNumber = false; pendingNumber = 0f }
                    pending.write(g.bytes)
                }
                is COSNumber -> addNumber(g.floatValue())
            }
        }
        flushString()
        if (hasPendingNumber) array.add(COSFloat(pendingNumber))
        replacements[index] = prefix + listOf(array, Operator.getOperator("TJ"))
    }

    private fun addPathPoints(index: Int, coords: FloatArray) {
        pathOps.add(index)
        pathSegments++
        var i = 0
        while (i + 1 < coords.size) {
            val p = gs.ctm.transformPoint(coords[i], coords[i + 1])
            pathXs.add(p.x)
            pathYs.add(p.y)
            i += 2
        }
    }

    private fun paintPath(index: Int) {
        if (boxes.isNotEmpty() && pathXs.isNotEmpty()) {
            val b = Box.ofPoints(pathXs.toFloatArray(), pathYs.toFloatArray())
            if (intersectsAny(b)) {
                if (!pathHasClip && boxes.any { it.contains(b) }) {
                    for (op in pathOps) replacements[op] = emptyList()
                    replacements[index] = emptyList()
                    changed = true
                } else if (pathSegments > MAX_SIMPLE_PATH_SEGMENTS) {
                    throw UnsupportedPageException("Karmaşık çizim seçim alanıyla kesişiyor.")
                }
            }
        }
        resetPath()
    }

    private fun resetPath() {
        pathOps.clear(); pathXs.clear(); pathYs.clear(); pathSegments = 0; pathHasClip = false
    }

    private fun doXObject(name: COSName, index: Int) {
        doCounts[name] = (doCounts[name] ?: 0) + 1
        if (boxes.isEmpty()) return
        when (val x = resources.getXObject(name)) {
            is PDImageXObject -> {
                val b = unitSquare()
                if (!intersectsAny(b)) return
                if (boxes.any { it.contains(b) }) {
                    replacements[index] = emptyList()
                } else {
                    val newName = redactImage(x)
                    replacements[index] = listOf(newName, Operator.getOperator("Do"))
                }
                replacedImages[name] = (replacedImages[name] ?: 0) + 1
                changed = true
            }
            is PDFormXObject -> {
                val bbox = x.bBox ?: throw UnsupportedPageException("İçerik bloğu sınırı yok.")
                val b = transformBox(x.matrix, bbox.lowerLeftX, bbox.lowerLeftY, bbox.upperRightX, bbox.upperRightY, gs.ctm)
                if (!intersectsAny(b)) return
                if (boxes.any { it.contains(b) }) {
                    replacements[index] = emptyList()
                } else {
                    val newName = redactForm(x) ?: return
                    replacements[index] = listOf(newName, Operator.getOperator("Do"))
                }
                replacedImages[name] = (replacedImages[name] ?: 0) + 1
                changed = true
            }
        }
    }

    private fun redactForm(form: PDFormXObject): COSName? {
        val stream: COSStream = form.cosObject
        if (depth + 1 > MAX_FORM_DEPTH) throw UnsupportedPageException("İç içe blok derinliği çok fazla.")
        if (stream in visited) throw UnsupportedPageException("Kendini çağıran içerik bloğu.")
        var childResources: PDResources? = null
        val child = ContentRedactor(
            doc = doc,
            content = form,
            initialResources = form.resources ?: resources,
            boxes = boxes,
            initialGs = gs.copy().also { it.ctm = form.matrix.multiply(gs.ctm) },
            depth = depth + 1,
            visited = visited + stream,
            onOwnResources = { childResources = it },
        )
        val tokens = child.run() ?: return null

        val copy = doc.document.createCOSStream()
        for ((key, value) in stream.entrySet()) {
            if (key.name !in streamKeysToDrop) copy.setItem(key, value)
        }
        copy.setItem(COSName.RESOURCES, (childResources ?: child.resources).cosObject)
        copy.createOutputStream(COSName.FLATE_DECODE).use { os -> ContentStreamWriter(os).writeTokens(tokens) }
        ensureOwnResources()
        return resources.add(PDFormXObject(copy), "Fx")
    }

    private fun ensureOwnResources() {
        if (ownResources) return
        val copy = COSDictionary(resources.cosObject)
        val xobjects = resources.cosObject.getCOSDictionary(COSName.XOBJECT)
        copy.setItem(COSName.XOBJECT, if (xobjects != null) COSDictionary(xobjects) else COSDictionary())
        resources = PDResources(copy)
        onOwnResources(resources)
        ownResources = true
    }

    private fun redactImage(image: PDImageXObject): COSName {
        if (image.isStencil) throw UnsupportedPageException("Şablon resim seçilen alanda.")
        val w = image.width
        val h = image.height
        if (w <= 0 || h <= 0 || w.toLong() * h.toLong() > MAX_IMAGE_PIXELS) {
            throw UnsupportedPageException("Resim çok büyük veya geçersiz.")
        }
        val decoded: Bitmap = try {
            image.image
        } catch (e: Throwable) {
            null
        } ?: throw UnsupportedPageException("Resim türü desteklenmiyor.")
        val bitmap = decoded.copy(Bitmap.Config.ARGB_8888, true)
            ?: throw UnsupportedPageException("Resim düzenlenemedi.")
        if (decoded !== bitmap) decoded.recycle()
        try {
            val inverse = invert(gs.ctm) ?: throw UnsupportedPageException("Resim konumu çözülemedi.")
            val sx = bitmap.width.toFloat()
            val sy = bitmap.height.toFloat()
            val canvas = Canvas(bitmap)
            val paint = Paint().apply {
                color = android.graphics.Color.BLACK
                xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC)
                isAntiAlias = false
            }
            val area = unitSquare()
            var painted = false
            for (box in boxes) {
                if (!box.intersects(area)) continue
                val corners = listOf(
                    box.left to box.bottom, box.right to box.bottom,
                    box.left to box.top, box.right to box.top,
                ).map { (x, y) -> inverse(x, y) }
                val us = corners.map { it.first }
                val vs = corners.map { it.second }
                val rect = RectF(
                    kotlin.math.floor(us.min() * sx - 1f).coerceIn(0f, sx),
                    kotlin.math.floor((1f - vs.max()) * sy - 1f).coerceIn(0f, sy),
                    kotlin.math.ceil(us.max() * sx + 1f).coerceIn(0f, sx),
                    kotlin.math.ceil((1f - vs.min()) * sy + 1f).coerceIn(0f, sy),
                )
                if (rect.width() <= 0f || rect.height() <= 0f) continue
                canvas.drawRect(rect, paint)
                painted = true
            }
            if (!painted) throw UnsupportedPageException("Resim bölgesi hesaplanamadı.")
            val sourceHasAlpha = image.cosObject.containsKey(COSName.SMASK) ||
                image.cosObject.containsKey(COSName.MASK)
            bitmap.setHasAlpha(sourceHasAlpha)
            val replacement = LosslessFactory.createFromImage(doc, bitmap)
            ensureOwnResources()
            return resources.add(replacement, "Rx")
        } finally {
            bitmap.recycle()
        }
    }

    private fun invert(m: Matrix): ((Float, Float) -> Pair<Float, Float>)? {
        val a = m.getValue(0, 0)
        val b = m.getValue(0, 1)
        val c = m.getValue(1, 0)
        val d = m.getValue(1, 1)
        val e = m.getValue(2, 0)
        val f = m.getValue(2, 1)
        val det = a * d - b * c
        if (kotlin.math.abs(det) < 1e-9f) return null
        return { x, y ->
            val dx = x - e
            val dy = y - f
            Pair((d * dx - c * dy) / det, (-b * dx + a * dy) / det)
        }
    }
}
