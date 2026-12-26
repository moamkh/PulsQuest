package com.example.gymtracker

import android.content.Context
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.GLES30
import android.opengl.Matrix
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.util.Log
import android.view.Surface
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import org.json.JSONArray
import java.nio.ByteBuffer
import java.nio.ByteOrder

private data class AtlasPart(val group: String, val kind: String, val first: Int, val count: Int, val name: String = "")

private data class AvatarPart(val globalIndex: Int, val first: Int, val count: Int)

private const val PQA_HEADER_BYTES = 92
private const val PQA_VERTEX_BYTES = 64
private const val PQA_REGIONS = 8
private val PQA_REGION_NAMES = listOf("abdomen", "left arm", "right arm", "chest", "head", "left leg", "right leg", "neck")

class AtlasRenderer(context: Context, private val engine: FlutterEngine) {
    private val appContext = context.applicationContext
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "pulse/atlas")
    private val main = Handler(Looper.getMainLooper())
    private val thread = HandlerThread("pulse-atlas-gl").apply { start() }
    private val handler = Handler(thread.looper)
    private val targets = mutableMapOf<Long, RenderTarget>()
    private val entries = mutableMapOf<Long, TextureRegistry.SurfaceTextureEntry>()

    fun register() {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> {
                    val entry = engine.renderer.createSurfaceTexture()
                    val id = entry.id()
                    entries[id] = entry
                    result.success(id)
                }
                "frame" -> async("frame", result) {
                    val view = call.view()
                    val id = (view["id"] as Number).toLong()
                    val target = targets.getOrPut(id) {
                        RenderTarget(
                            appContext,
                            entries.getValue(id),
                            (view["width"] as Number).toInt(),
                            (view["height"] as Number).toInt(),
                        )
                    }
                    target.frame(view)
                }
                "pick" -> async("pick", result) {
                    val view = call.view()
                    targets.getValue((view["id"] as Number).toLong()).pick(view)
                }
                "close" -> async("close", result) {
                    val id = (call.argument<Number>("id"))!!.toLong()
                    targets.remove(id)?.close()
                    val entry = entries.remove(id)
                    main.post { entry?.release() }
                    null
                }
                else -> result.notImplemented()
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        handler.post {
            targets.values.forEach { it.close() }
            targets.clear()
            val allEntries = entries.values.toList()
            entries.clear()
            main.post { allEntries.forEach { it.release() } }
        }
        thread.quitSafely()
    }

    private fun async(action: String, result: MethodChannel.Result, block: () -> Any?) {
        handler.post {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (error: Throwable) {
                fail(action, error, result)
            }
        }
    }

    private fun fail(action: String, error: Throwable, result: MethodChannel.Result) {
        Log.e("AtlasRenderer", "$action failed: ${error.message}", error)
        main.post { result.error("ATLAS_$action", error.message, null) }
    }
}

private class RenderTarget(
    private val context: Context,
    private val entry: TextureRegistry.SurfaceTextureEntry,
    initialWidth: Int,
    initialHeight: Int,
) {
    private val display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
    private val config: EGLConfig
    private val eglContext: android.opengl.EGLContext
    private lateinit var windowSurface: android.opengl.EGLSurface
    private lateinit var surface: Surface
    private var width = initialWidth
    private var height = initialHeight
    private var program = 0
    private var vao = 0
    private var vertexBuffer = 0
    private var indexBuffer = 0
    private val parts = mutableListOf<AtlasPart>()
    private val uniformLocations = mutableMapOf<String, Int>()
    private var loggedFirstFrame = false
    private var avatarProfile: String? = null
    private var avatarVao = 0
    private var avatarVertexBuffer = 0
    private var avatarIndexBuffer = 0
    private val avatarRefCm = FloatArray(12)
    private var avatarParts = listOf<AvatarPart>()
    private val avatarUnavailable = mutableSetOf<String>()

    init {
        val version = IntArray(2)
        check(EGL14.eglInitialize(display, version, 0, version, 1)) { "eglInitialize failed" }
        val configs = arrayOfNulls<EGLConfig>(32)
        val count = IntArray(1)
        val attributes = intArrayOf(
            EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT,
            EGL14.EGL_RED_SIZE, 8,
            EGL14.EGL_GREEN_SIZE, 8,
            EGL14.EGL_BLUE_SIZE, 8,
            EGL14.EGL_ALPHA_SIZE, 8,
            EGL14.EGL_DEPTH_SIZE, 16,
            EGL14.EGL_SAMPLES, 0,
            EGL14.EGL_NONE,
        )
        check(EGL14.eglChooseConfig(display, attributes, 0, configs, 0, configs.size, count, 0) && count[0] > 0) {
            "No RGBA8 depth16 EGL configs"
        }
        EGL14.eglBindAPI(EGL14.EGL_OPENGL_ES_API)
        var selectedConfig: EGLConfig? = null
        var selectedContext: android.opengl.EGLContext? = null
        for (candidate in configs.take(count[0]).filterNotNull()) {
            val context = EGL14.eglCreateContext(
                display,
                candidate,
                EGL14.EGL_NO_CONTEXT,
                intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE),
                0,
            )
            if (context != EGL14.EGL_NO_CONTEXT) {
                selectedConfig = candidate
                selectedContext = context
                break
            }
        }
        check(selectedConfig != null && selectedContext != null) { "No config accepted an ES3 context: ${eglError()}" }
        config = selectedConfig!!
        eglContext = selectedContext!!
        entry.surfaceTexture().setDefaultBufferSize(width, height)
        createWindow()
        current()
        Log.i("AtlasRenderer", "GL version: ${GLES30.glGetString(GLES30.GL_VERSION)}")
        program = linkProgram(readAsset("studio.vert"), readAsset("studio.frag"))
        parts += readParts()
        createMeshBuffers()
    }

    fun frame(view: Map<String, Any?>): Map<String, Any> {
        resize(view)
        current()
        val first = !loggedFirstFrame
        val limited = render(view, false)
        if (first) {
            val pixel = ByteBuffer.allocateDirect(4).order(ByteOrder.nativeOrder())
            GLES30.glReadPixels(width / 2, height / 2, 1, 1, GLES30.GL_RGBA, GLES30.GL_UNSIGNED_BYTE, pixel)
            Log.i("AtlasRenderer", "Center RGB ${pixel.get(0).toInt() and 255},${pixel.get(1).toInt() and 255},${pixel.get(2).toInt() and 255}")
        }
        check(EGL14.eglSwapBuffers(display, windowSurface)) { "eglSwapBuffers failed" }
        if (first) {
            render(view, false)
            check(EGL14.eglSwapBuffers(display, windowSurface)) { "Second eglSwapBuffers failed" }
        }
        return mapOf("avatarLimited" to limited)
    }

    fun pick(view: Map<String, Any?>): Int {
        resize(view)
        current()
        render(view, true)
        val x = ((view["x"] as Number).toDouble() * width).toInt().coerceIn(0, width - 1)
        val y = ((1.0 - (view["y"] as Number).toDouble()) * height).toInt().coerceIn(0, height - 1)
        val pixel = ByteBuffer.allocateDirect(4).order(ByteOrder.nativeOrder())
        GLES30.glFinish()
        GLES30.glReadPixels(x, y, 1, 1, GLES30.GL_RGBA, GLES30.GL_UNSIGNED_BYTE, pixel)
        val id = (pixel.get(0).toInt() and 255) or
            ((pixel.get(1).toInt() and 255) shl 8) or
            ((pixel.get(2).toInt() and 255) shl 16)
        val result = if (id == 0) -1 else id - 1
        Log.i("AtlasRenderer", "Pick at $x,$y returned $result")
        return result
    }

    private fun resize(view: Map<String, Any?>) {
        val nextWidth = (view["width"] as Number).toInt().coerceAtLeast(1)
        val nextHeight = (view["height"] as Number).toInt().coerceAtLeast(1)
        if (nextWidth != width || nextHeight != height) {
            EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            EGL14.eglDestroySurface(display, windowSurface)
            surface.release()
            width = nextWidth
            height = nextHeight
            entry.surfaceTexture().setDefaultBufferSize(width, height)
            createWindow()
            current()
        }
        GLES30.glViewport(0, 0, width, height)
    }

    private fun createWindow() {
        surface = Surface(entry.surfaceTexture())
        windowSurface = EGL14.eglCreateWindowSurface(display, config, surface, null, 0)
        check(windowSurface != EGL14.EGL_NO_SURFACE) { "eglCreateWindowSurface failed: ${eglError()}" }
        val actualWidth = IntArray(1)
        val actualHeight = IntArray(1)
        EGL14.eglQuerySurface(display, windowSurface, EGL14.EGL_WIDTH, actualWidth, 0)
        EGL14.eglQuerySurface(display, windowSurface, EGL14.EGL_HEIGHT, actualHeight, 0)
        Log.i("AtlasRenderer", "EGL surface ${actualWidth[0]}x${actualHeight[0]}")
    }

    private fun render(view: Map<String, Any?>, picking: Boolean): Boolean {
        GLES30.glViewport(0, 0, width, height)
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glDisable(GLES30.GL_BLEND)
        GLES30.glDisable(GLES30.GL_DITHER)
        GLES30.glDisable(GLES30.GL_CULL_FACE)
        if (picking) {
            GLES30.glClearColor(0f, 0f, 0f, 1f)
        } else {
            GLES30.glClearColor(21f / 255f, 28f / 255f, 49f / 255f, 1f)
        }
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)

        val layer = (view["layer"] as Number).toInt()
        val avatarProfileName = (view["avatarProfile"] as? String)?.takeIf { it.isNotBlank() } ?: "neutral"
        val avatarActive = layer == 3 && ensureAvatar(avatarProfileName)

        GLES30.glUseProgram(program)
        GLES30.glBindVertexArray(vao)

        val deep = view["deep"] == true
        val yaw = Math.toDegrees((view["yaw"] as Number).toDouble()).toFloat()
        val pitch = Math.toDegrees((view["pitch"] as Number).toDouble()).toFloat()
        val center = (view["center"] as Number).toDouble().toFloat()
        val span = (view["span"] as Number).toDouble().toFloat()
        val aspect = width.toFloat() / height.toFloat()
        val model = FloatArray(16)
        Matrix.setIdentityM(model, 0)
        Matrix.rotateM(model, 0, pitch, 1f, 0f, 0f)
        Matrix.rotateM(model, 0, yaw, 0f, 1f, 0f)
        Matrix.translateM(model, 0, 0f, -center, 0f)
        val projection = FloatArray(16)
        Matrix.orthoM(projection, 0, -span * aspect / 2f, span * aspect / 2f, -span / 2f, span / 2f, -4f, 4f)
        Matrix.translateM(
            projection,
            0,
            (view["panX"] as Number).toDouble().toFloat() * span * aspect,
            -(view["panY"] as Number).toDouble().toFloat() * span,
            0f,
        )
        val mvp = FloatArray(16)
        Matrix.multiplyMM(mvp, 0, projection, 0, model, 0)
        uniformMatrix("uMvp", mvp)
        uniformMatrix("uModel", model)
        val shape = (view["shape"] as List<*>).map { (it as Number).toDouble().toFloat() }
        GLES30.glUniform4f(location("uShape"), shape[0], shape[1], shape[2], shape[3])
        val avatarHeight = (view["avatarHeight"] as? Number)?.toFloat() ?: 1f
        GLES30.glUniform1f(location("uHeight"), avatarHeight)
        val shapeAdjust = view["avatarShape"] as? List<*>
        fun adjustment(index: Int) = (shapeAdjust?.getOrNull(index) as? Number)?.toFloat() ?: 0f
        GLES30.glUniform3f(location("uShapeAdjust"), adjustment(0), adjustment(1), adjustment(2))
        GLES30.glUniform1i(location("uPick"), if (picking) 1 else 0)
        val selected = (view["selected"] as Number).toInt()
        val hidden = (view["hidden"] as List<*>).map { (it as Number).toInt() }.toSet()
        val highlights = (view["highlights"] as List<*>).map { (it as Number).toInt() }.toSet()
        var drawCalls = 0

        for (index in parts.indices) {
            val part = parts[index]
            if (index in hidden || !visible(layer, deep, part.group)) continue
            if (avatarActive && part.group == "skin") continue
            val kind = when (part.group) {
                "bones" -> 0
                "organs" -> 2
                "skin" -> 3
                else -> 1
            }
            GLES30.glUniform1i(location("uKind"), kind)
            val state = if (index == selected) 2 else if (index in highlights) 1 else 0
            GLES30.glUniform1i(location("uState"), state)
            val id = index + 1
            GLES30.glUniform3f(
                location("uId"),
                (id and 255) / 255f,
                ((id shr 8) and 255) / 255f,
                ((id shr 16) and 255) / 255f,
            )
            GLES30.glDrawElements(GLES30.GL_TRIANGLES, part.count, GLES30.GL_UNSIGNED_INT, part.first * 4)
            drawCalls++
        }
        var avatarLimited = false
        if (avatarActive) {
            val gains = avatarGains(view)
            avatarLimited = gains.second
            GLES30.glUniform4fv(location("uGain[0]"), 3, gains.first, 0)
            GLES30.glBindVertexArray(avatarVao)
            GLES30.glUniform1i(location("uKind"), 4)
            for (part in avatarParts) {
                if (part.globalIndex in hidden) continue
                val state = if (part.globalIndex == selected) 2 else if (part.globalIndex in highlights) 1 else 0
                GLES30.glUniform1i(location("uState"), state)
                val id = part.globalIndex + 1
                GLES30.glUniform3f(
                    location("uId"),
                    (id and 255) / 255f,
                    ((id shr 8) and 255) / 255f,
                    ((id shr 16) and 255) / 255f,
                )
                GLES30.glDrawElements(GLES30.GL_TRIANGLES, part.count, GLES30.GL_UNSIGNED_INT, part.first * 4)
                drawCalls++
            }
        }
        GLES30.glBindVertexArray(0)
        if (!loggedFirstFrame && !picking) {
            Log.i("AtlasRenderer", "Rendered $drawCalls calls at ${width}x$height; GL error ${GLES30.glGetError()}; MVP ${mvp.joinToString()}")
            loggedFirstFrame = true
        }
        return avatarLimited
    }

    private fun visible(layer: Int, deep: Boolean, group: String): Boolean = when (layer) {
        0 -> group == "bones" || group == "deep" || (!deep && group == "surface")
        1 -> group == "bones"
        2 -> group == "organs"
        3 -> group == "skin"
        else -> false
    }

    private fun ensureAvatar(profile: String): Boolean {
        if (profile != avatarProfile) {
            disposeAvatar()
            avatarProfile = profile
        }
        if (avatarVao != 0) return true
        if (profile in avatarUnavailable) return false
        val bytes = try {
            readAssetBytes("$profile.pqa")
        } catch (missing: java.io.FileNotFoundException) {
            Log.w("AtlasRenderer", "Avatar profile $profile not bundled; using legacy skin stream")
            avatarUnavailable += profile
            return false
        }
        loadAvatar(bytes)
        return true
    }

    private fun loadAvatar(bytes: ByteArray) {
        val profile = avatarProfile
        check(bytes.size >= PQA_HEADER_BYTES) { "PQA avatar $profile too small: ${bytes.size} bytes" }
        val magic = String(bytes, 0, 4, Charsets.US_ASCII)
        check(magic == "PQA1") { "PQA avatar $profile has bad magic '$magic'" }
        val header = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        val vertexCount = header.getInt(4)
        val indexCount = header.getInt(8)
        check(vertexCount > 0 && indexCount > 0) {
            "PQA avatar $profile has invalid counts vertices=$vertexCount indices=$indexCount"
        }
        val vertexBytes = vertexCount.toLong() * PQA_VERTEX_BYTES
        val indexBytes = indexCount.toLong() * 4
        val expected = PQA_HEADER_BYTES + vertexBytes + indexBytes
        check(expected == bytes.size.toLong()) {
            "PQA avatar $profile size mismatch: header implies $expected bytes, file has ${bytes.size}"
        }
        val vertexByteCount = vertexBytes.toInt()
        val indexByteCount = indexBytes.toInt()
        for (k in 0 until 12) avatarRefCm[k] = header.getFloat(12 + k * 4)
        check(avatarRefCm.all { it.isFinite() && it > 0f }) {
            "PQA avatar $profile has invalid reference circumferences"
        }
        val regionFirst = IntArray(PQA_REGIONS)
        val regionCount = IntArray(PQA_REGIONS)
        var offset = 0
        for (region in 0 until PQA_REGIONS) {
            val count = header.getInt(60 + region * 4)
            check(count >= 0) { "PQA avatar $profile has negative region count $count for ${PQA_REGION_NAMES[region]}" }
            regionFirst[region] = offset
            regionCount[region] = count
            offset += count
        }
        check(offset == indexCount) {
            "PQA avatar $profile region counts sum to $offset but header says $indexCount indices"
        }
        val draws = mutableListOf<AvatarPart>()
        for (index in parts.indices) {
            val part = parts[index]
            if (part.group != "skin") continue
            val region = PQA_REGION_NAMES.indexOf(part.name.lowercase())
            if (region < 0 || regionCount[region] == 0) continue
            draws += AvatarPart(index, regionFirst[region], regionCount[region])
        }
        val ids = IntArray(3)
        GLES30.glGenVertexArrays(1, ids, 0)
        val newVao = ids[0]
        GLES30.glBindVertexArray(newVao)
        GLES30.glGenBuffers(2, ids, 0)
        val newVertexBuffer = ids[0]
        val newIndexBuffer = ids[1]
        val vertexData = ByteBuffer.allocateDirect(vertexByteCount).order(ByteOrder.LITTLE_ENDIAN)
        vertexData.put(bytes, PQA_HEADER_BYTES, vertexByteCount)
        vertexData.position(0)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, newVertexBuffer)
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, vertexByteCount, vertexData, GLES30.GL_STATIC_DRAW)
        val indexData = ByteBuffer.allocateDirect(indexByteCount).order(ByteOrder.LITTLE_ENDIAN)
        indexData.put(bytes, PQA_HEADER_BYTES + vertexByteCount, indexByteCount)
        indexData.position(0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, newIndexBuffer)
        GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, indexByteCount, indexData, GLES30.GL_STATIC_DRAW)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_SHORT, false, PQA_VERTEX_BYTES, 0)
        GLES30.glEnableVertexAttribArray(1)
        GLES30.glVertexAttribPointer(1, 3, GLES30.GL_BYTE, true, PQA_VERTEX_BYTES, 8)
        GLES30.glEnableVertexAttribArray(2)
        GLES30.glVertexAttribPointer(2, 4, GLES30.GL_UNSIGNED_BYTE, true, PQA_VERTEX_BYTES, 12)
        for (attribute in 3..8) {
            GLES30.glEnableVertexAttribArray(attribute)
            GLES30.glVertexAttribPointer(attribute, 4, GLES30.GL_SHORT, false, PQA_VERTEX_BYTES, 16 + (attribute - 3) * 8)
        }
        GLES30.glBindVertexArray(0)
        avatarVao = newVao
        avatarVertexBuffer = newVertexBuffer
        avatarIndexBuffer = newIndexBuffer
        avatarParts = draws
        Log.i(
            "AtlasRenderer",
            "Loaded avatar profile $profile: $vertexCount vertices, $indexCount indices, ${draws.size} skin parts, refCm ${avatarRefCm.joinToString()}",
        )
    }

    private fun disposeAvatar() {
        if (avatarVao != 0) {
            GLES30.glDeleteVertexArrays(1, intArrayOf(avatarVao), 0)
            avatarVao = 0
        }
        if (avatarVertexBuffer != 0 || avatarIndexBuffer != 0) {
            GLES30.glDeleteBuffers(2, intArrayOf(avatarVertexBuffer, avatarIndexBuffer), 0)
            avatarVertexBuffer = 0
            avatarIndexBuffer = 0
        }
        avatarParts = emptyList()
    }

    private fun avatarGains(view: Map<String, Any?>): Pair<FloatArray, Boolean> {
        val targets = (view["avatarTargets"] as? List<*>)?.map { (it as? Number)?.toDouble() ?: 0.0 } ?: emptyList()
        val scales = (view["avatarScales"] as? List<*>)?.map { (it as? Number)?.toDouble() ?: 1.0 } ?: emptyList()
        val gains = FloatArray(12)
        var capped = false
        for (k in 0 until 12) {
            val target = targets.getOrElse(k) { 0.0 }
            val scale = scales.getOrElse(k) { 1.0 }
            val reference = avatarRefCm[k].toDouble()
            val raw = if (target > 0.0 && reference > 0.0) target / reference - 1.0 else scale - 1.0
            val clamped = raw.coerceIn(-0.32, 0.42)
            if (clamped != raw) capped = true
            gains[k] = clamped.toFloat()
        }
        return gains to capped
    }

    private fun createMeshBuffers() {

        val names = IntArray(3)
        GLES30.glGenVertexArrays(1, names, 0)
        vao = names[0]
        GLES30.glBindVertexArray(vao)
        GLES30.glGenBuffers(2, names, 0)
        vertexBuffer = names[0]
        indexBuffer = names[1]
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, vertexBuffer)
        uploadMeshBuffer(GLES30.GL_ARRAY_BUFFER, "vertices.bin")
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, indexBuffer)
        uploadMeshBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, "indices.bin")
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_SHORT, false, 16, 0)
        GLES30.glEnableVertexAttribArray(1)
        GLES30.glVertexAttribPointer(1, 3, GLES30.GL_BYTE, true, 16, 8)
        GLES30.glEnableVertexAttribArray(2)
        GLES30.glVertexAttribPointer(2, 3, GLES30.GL_UNSIGNED_BYTE, true, 16, 12)
        GLES30.glBindVertexArray(0)
    }

    private fun linkProgram(vertexSource: String, fragmentSource: String): Int {
        val vertex = compileShader(GLES30.GL_VERTEX_SHADER, vertexSource)
        val fragment = compileShader(GLES30.GL_FRAGMENT_SHADER, fragmentSource)
        val linked = GLES30.glCreateProgram()
        GLES30.glAttachShader(linked, vertex)
        GLES30.glAttachShader(linked, fragment)
        GLES30.glBindAttribLocation(linked, 0, "point")
        GLES30.glBindAttribLocation(linked, 1, "normal")
        GLES30.glBindAttribLocation(linked, 2, "pigment")
        for (deform in 0..5) {
            GLES30.glBindAttribLocation(linked, 3 + deform, "deformation$deform")
        }
        GLES30.glLinkProgram(linked)
        val status = IntArray(1)
        GLES30.glGetProgramiv(linked, GLES30.GL_LINK_STATUS, status, 0)
        val log = GLES30.glGetProgramInfoLog(linked)
        GLES30.glDeleteShader(vertex)
        GLES30.glDeleteShader(fragment)
        check(status[0] != 0) { "Shader link failed: $log" }
        return linked
    }

    private fun compileShader(type: Int, source: String): Int {
        val shader = GLES30.glCreateShader(type)
        GLES30.glShaderSource(shader, source)
        GLES30.glCompileShader(shader)
        val status = IntArray(1)
        GLES30.glGetShaderiv(shader, GLES30.GL_COMPILE_STATUS, status, 0)
        val log = GLES30.glGetShaderInfoLog(shader)
        check(status[0] != 0) { "Shader compile failed: $log" }
        return shader
    }

    private fun readParts(): List<AtlasPart> {
        val json = JSONArray(readAsset("atlas.json"))
        return List(json.length()) { index ->
            val item = json.getJSONObject(index)
            AtlasPart(
                item.getString("group"),
                item.getString("kind"),
                item.getInt("first"),
                item.getInt("count"),
                item.optString("name"),
            )
        }
    }

    private fun readAsset(name: String): String = readAssetBytes(name).toString(Charsets.UTF_8)

    private fun readAssetBytes(name: String): ByteArray {
        val lookup = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset("assets/anatomy/$name")
        return context.assets.open(lookup).use { it.readBytes() }
    }

    private fun uploadMeshBuffer(target: Int, name: String) {
        val lookup = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset("assets/anatomy/$name")
        val stream = context.assets.open(lookup).buffered()
        val total = stream.available()
        val direct = ByteBuffer.allocateDirect(64 * 1024).order(ByteOrder.LITTLE_ENDIAN)
        val chunk = ByteArray(64 * 1024)
        Log.i("AtlasRenderer", "Uploading $name as $total bytes")
        GLES30.glBufferData(target, total, null, GLES30.GL_STATIC_DRAW)
        var offset = 0
        stream.use { input ->
            while (true) {
                val count = input.read(chunk)
                if (count < 0) break
                direct.clear()
                direct.put(chunk, 0, count)
                direct.position(0)
                GLES30.glBufferSubData(target, offset, count, direct)
                offset += count
            }
        }
    }

    private fun current() {
        check(EGL14.eglMakeCurrent(display, windowSurface, windowSurface, eglContext)) { "eglMakeCurrent failed: ${eglError()}" }
    }

    private fun eglError(): String = "0x${EGL14.eglGetError().toString(16)}"

    private fun uniformMatrix(name: String, value: FloatArray) {
        GLES30.glUniformMatrix4fv(location(name), 1, false, value, 0)
    }

    private fun location(name: String): Int = uniformLocations.getOrPut(name) {
        GLES30.glGetUniformLocation(program, name)
    }

    fun close() {
        current()
        if (program != 0) GLES30.glDeleteProgram(program)
        val buffers = intArrayOf(vertexBuffer, indexBuffer)
        GLES30.glDeleteBuffers(2, buffers, 0)
        if (vao != 0) GLES30.glDeleteVertexArrays(1, intArrayOf(vao), 0)
        disposeAvatar()
        EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
        EGL14.eglDestroySurface(display, windowSurface)
        EGL14.eglDestroyContext(display, eglContext)
        EGL14.eglTerminate(display)
        surface.release()
    }
}

private fun MethodCall.view(): Map<String, Any?> = arguments as Map<String, Any?>

private inline fun check(value: Boolean, lazyMessage: () -> String) {
    if (!value) throw IllegalStateException(lazyMessage())
}
