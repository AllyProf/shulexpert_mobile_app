package com.shulexpert.shule_xpert

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.content.pm.PackageManager
import android.graphics.Color
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import android.os.Bundle
import android.view.GestureDetector
import android.view.Gravity
import android.view.MotionEvent
import android.view.ScaleGestureDetector
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import com.google.ar.core.Anchor
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Coordinates2d
import com.google.ar.core.Plane
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import org.json.JSONObject
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sqrt

class ExplorerArActivity : Activity(), GLSurfaceView.Renderer {
  private lateinit var surface: GLSurfaceView
  private lateinit var status: TextView
  private var session: Session? = null
  private var installRequested = false
  private var permissionRequested = false
  private var failed = false
  private var resumed = false

  private var cameraTexture = 0
  private var cameraProgram = 0
  private var modelProgram = 0
  private var vertexCount = 0
  private var modelBuffer: FloatBuffer? = null
  private val quad = floats(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f))
  private val tex = floats(FloatArray(8))

  private var anchor: Anchor? = null
  @Volatile private var pendingTap: Pair<Float, Float>? = null
  @Volatile private var resetRequested = false
  @Volatile private var rotation = 0f
  @Volatile private var userScale = 1f
  private var lastStatus = ""

  private val projection = FloatArray(16)
  private val view = FloatArray(16)
  private val anchorMatrix = FloatArray(16)
  private val local = FloatArray(16)
  private val model = FloatArray(16)
  private val temp = FloatArray(16)
  private val mvp = FloatArray(16)

  companion object {
    private fun floats(values: FloatArray): FloatBuffer =
      ByteBuffer.allocateDirect(values.size * 4)
        .order(ByteOrder.nativeOrder())
        .asFloatBuffer()
        .apply {
          put(values)
          position(0)
        }
  }

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

    try {
      loadModel()
    } catch (e: Exception) {
      // Show the error after creating the layout.
      lastStatus = "Unable to load this 3D model."
    }

    val root = FrameLayout(this)
    root.setBackgroundColor(Color.BLACK)
    surface = GLSurfaceView(this)
    surface.setEGLContextClientVersion(2)
    surface.setEGLConfigChooser(8, 8, 8, 8, 16, 0)
    surface.preserveEGLContextOnPause = true
    surface.setRenderer(this)
    surface.renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY
    root.addView(surface, FrameLayout.LayoutParams(-1, -1))

    val top = LinearLayout(this).apply {
      orientation = LinearLayout.VERTICAL
      setPadding(32, 48, 32, 24)
      setBackgroundColor(Color.argb(150, 0, 0, 0))
    }
    val title = TextView(this).apply {
      text = intent.getStringExtra("title") ?: "Augmented reality"
      setTextColor(Color.WHITE)
      textSize = 20f
    }
    status = TextView(this).apply {
      text = "Move your phone slowly to find a flat surface."
      setTextColor(Color.WHITE)
      textSize = 14f
      setPadding(0, 12, 0, 0)
    }
    top.addView(title)
    top.addView(status)
    root.addView(top, FrameLayout.LayoutParams(-1, -2, Gravity.TOP))

    val bottom = LinearLayout(this).apply {
      orientation = LinearLayout.HORIZONTAL
      gravity = Gravity.CENTER
      setPadding(24, 20, 24, 48)
      setBackgroundColor(Color.argb(150, 0, 0, 0))
    }
    val reset = Button(this).apply {
      text = "Reset"
      setOnClickListener {
        resetRequested = true
        rotation = 0f
        userScale = 1f
      }
    }
    val close = Button(this).apply {
      text = "Close"
      setOnClickListener { finish() }
    }
    bottom.addView(reset, LinearLayout.LayoutParams(0, -2, 1f))
    bottom.addView(close, LinearLayout.LayoutParams(0, -2, 1f))
    root.addView(bottom, FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM))
    setContentView(root)

    val scaleDetector = ScaleGestureDetector(
      this,
      object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
        override fun onScale(detector: ScaleGestureDetector): Boolean {
          userScale = (userScale * detector.scaleFactor).coerceIn(0.3f, 3f)
          return true
        }
      }
    )
    val gestures = GestureDetector(
      this,
      object : GestureDetector.SimpleOnGestureListener() {
        override fun onDown(e: MotionEvent): Boolean = true

        override fun onSingleTapUp(e: MotionEvent): Boolean {
          pendingTap = Pair(e.x, e.y)
          return true
        }

        override fun onScroll(
          e1: MotionEvent?,
          e2: MotionEvent,
          distanceX: Float,
          distanceY: Float
        ): Boolean {
          if (!scaleDetector.isInProgress && e2.pointerCount == 1) {
            rotation -= distanceX * 0.4f
          }
          return true
        }
      }
    )
    surface.setOnTouchListener(View.OnTouchListener { _, event ->
      scaleDetector.onTouchEvent(event)
      gestures.onTouchEvent(event)
      true
    })

    if (modelBuffer == null) {
      fail("Unable to load this 3D model.")
    }
  }

  private fun fail(message: String) {
    if (failed || isFinishing) return
    failed = true
    AlertDialog.Builder(this)
      .setTitle("Augmented reality")
      .setMessage(message)
      .setCancelable(false)
      .setPositiveButton("OK") { _, _ -> finish() }
      .show()
  }

  override fun onResume() {
    super.onResume()
    if (failed) return
    if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
      if (!permissionRequested) {
        permissionRequested = true
        requestPermissions(arrayOf(Manifest.permission.CAMERA), 4102)
      } else {
        fail("Camera permission is required to view models in augmented reality.")
      }
      return
    }
    try {
      if (session == null) {
        when (ArCoreApk.getInstance().requestInstall(this, !installRequested)) {
          ArCoreApk.InstallStatus.INSTALL_REQUESTED -> {
            installRequested = true
            return
          }
          ArCoreApk.InstallStatus.INSTALLED -> {}
          else -> {}
        }
        val created = Session(this)
        val config = Config(created).apply {
          planeFindingMode = Config.PlaneFindingMode.HORIZONTAL_AND_VERTICAL
          updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE
          lightEstimationMode = Config.LightEstimationMode.AMBIENT_INTENSITY
        }
        created.configure(config)
        session = created
      }
      session?.resume()
      resumed = true
      surface.onResume()
    } catch (e: Exception) {
      fail("Augmented reality could not start on this device. ${e.localizedMessage ?: ""}")
    }
  }

  override fun onRequestPermissionsResult(
    requestCode: Int,
    permissions: Array<out String>,
    grantResults: IntArray
  ) {
    super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    if (requestCode == 4102) {
      if (grantResults.isEmpty() || grantResults[0] != PackageManager.PERMISSION_GRANTED) {
        fail("Camera permission is required to view models in augmented reality.")
      }
    }
  }

  override fun onPause() {
    super.onPause()
    if (resumed) {
      surface.onPause()
      session?.pause()
      resumed = false
    }
  }

  override fun onDestroy() {
    anchor?.detach()
    anchor = null
    session?.close()
    session = null
    super.onDestroy()
  }

  private fun shader(type: Int, source: String): Int {
    val id = GLES20.glCreateShader(type)
    GLES20.glShaderSource(id, source)
    GLES20.glCompileShader(id)
    val compiled = IntArray(1)
    GLES20.glGetShaderiv(id, GLES20.GL_COMPILE_STATUS, compiled, 0)
    if (compiled[0] == 0) {
      val log = GLES20.glGetShaderInfoLog(id)
      GLES20.glDeleteShader(id)
      throw IllegalStateException(log)
    }
    return id
  }

  private fun program(vertex: String, fragment: String): Int {
    val id = GLES20.glCreateProgram()
    GLES20.glAttachShader(id, shader(GLES20.GL_VERTEX_SHADER, vertex))
    GLES20.glAttachShader(id, shader(GLES20.GL_FRAGMENT_SHADER, fragment))
    GLES20.glLinkProgram(id)
    val linked = IntArray(1)
    GLES20.glGetProgramiv(id, GLES20.GL_LINK_STATUS, linked, 0)
    if (linked[0] == 0) {
      throw IllegalStateException(GLES20.glGetProgramInfoLog(id))
    }
    return id
  }

  override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
    try {
      GLES20.glClearColor(0f, 0f, 0f, 1f)
      cameraProgram = program(
        """
        attribute vec4 aPosition;
        attribute vec2 aTexCoord;
        varying vec2 vTexCoord;
        void main() {
          gl_Position = aPosition;
          vTexCoord = aTexCoord;
        }
        """.trimIndent(),
        """
        #extension GL_OES_EGL_image_external : require
        precision mediump float;
        varying vec2 vTexCoord;
        uniform samplerExternalOES sTexture;
        void main() {
          gl_FragColor = texture2D(sTexture, vTexCoord);
        }
        """.trimIndent()
      )
      modelProgram = program(
        """
        uniform mat4 uMvp;
        uniform mat4 uModel;
        attribute vec3 aPosition;
        attribute vec3 aNormal;
        attribute vec3 aColor;
        varying vec3 vColor;
        void main() {
          vec3 n = normalize((uModel * vec4(aNormal, 0.0)).xyz);
          float light = 0.62 + 0.38 * abs(dot(n, normalize(vec3(0.3, 0.8, 0.5))));
          vColor = aColor * light;
          gl_Position = uMvp * vec4(aPosition, 1.0);
        }
        """.trimIndent(),
        """
        precision mediump float;
        varying vec3 vColor;
        void main() {
          gl_FragColor = vec4(vColor, 1.0);
        }
        """.trimIndent()
      )
      val textures = IntArray(1)
      GLES20.glGenTextures(1, textures, 0)
      cameraTexture = textures[0]
      GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, cameraTexture)
      GLES20.glTexParameteri(
        GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
        GLES20.GL_TEXTURE_MIN_FILTER,
        GLES20.GL_LINEAR
      )
      GLES20.glTexParameteri(
        GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
        GLES20.GL_TEXTURE_MAG_FILTER,
        GLES20.GL_LINEAR
      )
      GLES20.glTexParameteri(
        GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
        GLES20.GL_TEXTURE_WRAP_S,
        GLES20.GL_CLAMP_TO_EDGE
      )
      GLES20.glTexParameteri(
        GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
        GLES20.GL_TEXTURE_WRAP_T,
        GLES20.GL_CLAMP_TO_EDGE
      )
    } catch (e: Exception) {
      runOnUiThread { fail("Unable to start the augmented reality renderer.") }
    }
  }

  override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
    GLES20.glViewport(0, 0, width, height)
    displayWidth = width
    displayHeight = height
  }

  @Volatile private var displayWidth = 1
  @Volatile private var displayHeight = 1

  private fun setStatus(message: String) {
    if (message == lastStatus) return
    lastStatus = message
    runOnUiThread { status.text = message }
  }

  override fun onDrawFrame(gl: GL10?) {
    GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT or GLES20.GL_DEPTH_BUFFER_BIT)
    val current = session ?: return
    if (!resumed || failed || cameraProgram == 0) return
    try {
      @Suppress("DEPRECATION")
      val displayRotation = windowManager.defaultDisplay.rotation
      current.setDisplayGeometry(displayRotation, displayWidth, displayHeight)
      current.setCameraTextureName(cameraTexture)
      val frame = current.update()
      if (frame.timestamp == 0L) return

      quad.position(0)
      tex.position(0)
      frame.transformCoordinates2d(
        Coordinates2d.OPENGL_NORMALIZED_DEVICE_COORDINATES,
        quad,
        Coordinates2d.TEXTURE_NORMALIZED,
        tex
      )
      drawCamera()

      if (resetRequested) {
        anchor?.detach()
        anchor = null
        resetRequested = false
      }

      val camera = frame.camera
      val tap = pendingTap
      if (tap != null) {
        pendingTap = null
        if (camera.trackingState == TrackingState.TRACKING) {
          val hit = frame.hitTest(tap.first, tap.second).firstOrNull {
            val trackable = it.trackable
            trackable is Plane &&
              trackable.trackingState == TrackingState.TRACKING &&
              trackable.isPoseInPolygon(it.hitPose)
          }
          if (hit != null) {
            anchor?.detach()
            anchor = hit.createAnchor()
          }
        }
      }

      val placed = anchor
      if (placed == null) {
        val found = current.getAllTrackables(Plane::class.java).any {
          it.trackingState == TrackingState.TRACKING
        }
        setStatus(
          if (found) "Tap a surface to place the model."
          else "Move your phone slowly to find a flat surface."
        )
        return
      }
      if (placed.trackingState != TrackingState.TRACKING ||
        camera.trackingState != TrackingState.TRACKING
      ) {
        setStatus("Move your phone slowly to restore tracking.")
        return
      }
      setStatus("Drag to rotate. Pinch to resize. Tap another surface to move.")

      camera.getProjectionMatrix(projection, 0, 0.05f, 100f)
      camera.getViewMatrix(view, 0)
      placed.pose.toMatrix(anchorMatrix, 0)

      Matrix.setIdentityM(local, 0)
      Matrix.rotateM(local, 0, rotation, 0f, 1f, 0f)
      val size = 0.25f * userScale
      Matrix.scaleM(local, 0, size, size, size)
      Matrix.translateM(local, 0, 0f, -bottomY, 0f)
      Matrix.multiplyMM(model, 0, anchorMatrix, 0, local, 0)
      Matrix.multiplyMM(temp, 0, view, 0, model, 0)
      Matrix.multiplyMM(mvp, 0, projection, 0, temp, 0)
      drawModel()
    } catch (e: Exception) {
      runOnUiThread {
        fail("Augmented reality stopped. ${e.localizedMessage ?: ""}")
      }
    }
  }

  private fun drawCamera() {
    GLES20.glDisable(GLES20.GL_DEPTH_TEST)
    GLES20.glDepthMask(false)
    GLES20.glUseProgram(cameraProgram)
    val pos = GLES20.glGetAttribLocation(cameraProgram, "aPosition")
    val uv = GLES20.glGetAttribLocation(cameraProgram, "aTexCoord")
    quad.position(0)
    tex.position(0)
    GLES20.glEnableVertexAttribArray(pos)
    GLES20.glEnableVertexAttribArray(uv)
    GLES20.glVertexAttribPointer(pos, 2, GLES20.GL_FLOAT, false, 0, quad)
    GLES20.glVertexAttribPointer(uv, 2, GLES20.GL_FLOAT, false, 0, tex)
    GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
    GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, cameraTexture)
    GLES20.glUniform1i(GLES20.glGetUniformLocation(cameraProgram, "sTexture"), 0)
    GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
    GLES20.glDisableVertexAttribArray(pos)
    GLES20.glDisableVertexAttribArray(uv)
    GLES20.glDepthMask(true)
  }

  private fun drawModel() {
    val buffer = modelBuffer ?: return
    GLES20.glEnable(GLES20.GL_DEPTH_TEST)
    GLES20.glDisable(GLES20.GL_CULL_FACE)
    GLES20.glUseProgram(modelProgram)
    GLES20.glUniformMatrix4fv(
      GLES20.glGetUniformLocation(modelProgram, "uMvp"), 1, false, mvp, 0
    )
    GLES20.glUniformMatrix4fv(
      GLES20.glGetUniformLocation(modelProgram, "uModel"), 1, false, model, 0
    )
    val names = arrayOf("aPosition", "aNormal", "aColor")
    val locations = IntArray(3)
    for (i in names.indices) {
      locations[i] = GLES20.glGetAttribLocation(modelProgram, names[i])
      buffer.position(i * 3)
      GLES20.glEnableVertexAttribArray(locations[i])
      GLES20.glVertexAttribPointer(
        locations[i], 3, GLES20.GL_FLOAT, false, 36, buffer
      )
    }
    GLES20.glDrawArrays(GLES20.GL_TRIANGLES, 0, vertexCount)
    for (location in locations) {
      GLES20.glDisableVertexAttribArray(location)
    }
    buffer.position(0)
  }

  private var bottomY = -1f

  private fun loadModel() {
    val asset = intent.getStringExtra("model") ?: return
    require(Regex("^assets/models/[a-z_]+\\.glb$").matches(asset))
    val hidden = intent.getStringArrayListExtra("hidden")?.toSet() ?: emptySet()
    val bytes = if (intent.getBooleanExtra("generated", false)) {
      java.io.File(cacheDir, "explorer_generated.glb").readBytes()
    } else {
      assets.open("flutter_assets/$asset").use { it.readBytes() }
    }
    val data = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
    require(data.getInt(0) == 0x46546C67)
    val jsonLength = data.getInt(12)
    val doc = JSONObject(String(bytes, 20, jsonLength, Charsets.UTF_8))
    val binary = 20 + jsonLength + 8
    val accessors = doc.getJSONArray("accessors")
    val views = doc.getJSONArray("bufferViews")
    val meshes = doc.getJSONArray("meshes")
    val materials = doc.getJSONArray("materials")
    val nodes = doc.getJSONArray("nodes")

    fun read(index: Int): DoubleArray {
      val a = accessors.getJSONObject(index)
      val v = views.getJSONObject(a.getInt("bufferView"))
      val components = when (a.getString("type")) {
        "SCALAR" -> 1
        "VEC2" -> 2
        "VEC3" -> 3
        "VEC4" -> 4
        else -> error("Unsupported accessor")
      }
      val type = a.getInt("componentType")
      val size = when (type) {
        5121 -> 1
        5123 -> 2
        else -> 4
      }
      val start = binary + v.optInt("byteOffset", 0) + a.optInt("byteOffset", 0)
      val stride = v.optInt("byteStride", components * size)
      val count = a.getInt("count")
      return DoubleArray(count * components) { n ->
        val p = start + (n / components) * stride + (n % components) * size
        when (type) {
          5121 -> (data.get(p).toInt() and 255).toDouble()
          5123 -> (data.getShort(p).toInt() and 65535).toDouble()
          5125 -> (data.getInt(p).toLong() and 0xffffffffL).toDouble()
          5126 -> data.getFloat(p).toDouble()
          else -> error("Unsupported component")
        }
      }
    }

    fun srgb(v: Double): Float {
      val c = if (v <= 0.0031308) v * 12.92 else 1.055 * v.pow(1.0 / 2.4) - 0.055
      return c.toFloat()
    }

    val output = ArrayList<Float>()
    val lo = FloatArray(3) { Float.POSITIVE_INFINITY }
    val hi = FloatArray(3) { Float.NEGATIVE_INFINITY }

    // Include hidden parts in the bounds so the model keeps a stable scale.
    for (n in 0 until nodes.length()) {
      val node = nodes.getJSONObject(n)
      if (!node.has("mesh")) continue
      val part = node.optJSONObject("extras")?.optString("part", node.optString("name"))
        ?: node.optString("name")
      val primitives = meshes.getJSONObject(node.getInt("mesh")).getJSONArray("primitives")
      for (p in 0 until primitives.length()) {
        val primitive = primitives.getJSONObject(p)
        val positions = read(primitive.getJSONObject("attributes").getInt("POSITION"))
        val indices = if (primitive.has("indices")) {
          read(primitive.getInt("indices"))
        } else {
          DoubleArray(positions.size / 3) { it.toDouble() }
        }
        val color = materials.getJSONObject(primitive.optInt("material", 0))
          .getJSONObject("pbrMetallicRoughness")
          .optJSONArray("baseColorFactor")
        val rgb = FloatArray(3) { i -> srgb(color?.optDouble(i, 0.7) ?: 0.7) }
        var i = 0
        while (i + 2 < indices.size) {
          val ids = intArrayOf(
            indices[i].toInt() * 3,
            indices[i + 1].toInt() * 3,
            indices[i + 2].toInt() * 3
          )
          for (id in ids) {
            for (axis in 0..2) {
              val value = positions[id + axis].toFloat()
              lo[axis] = min(lo[axis], value)
              hi[axis] = max(hi[axis], value)
            }
          }
          if (part !in hidden) {
            val ux = positions[ids[1]] - positions[ids[0]]
            val uy = positions[ids[1] + 1] - positions[ids[0] + 1]
            val uz = positions[ids[1] + 2] - positions[ids[0] + 2]
            val vx = positions[ids[2]] - positions[ids[0]]
            val vy = positions[ids[2] + 1] - positions[ids[0] + 1]
            val vz = positions[ids[2] + 2] - positions[ids[0] + 2]
            var nx = uy * vz - uz * vy
            var ny = uz * vx - ux * vz
            var nz = ux * vy - uy * vx
            val length = sqrt(nx * nx + ny * ny + nz * nz)
            if (length > 1e-12) {
              nx /= length
              ny /= length
              nz /= length
              for (id in ids) {
                output.add(positions[id].toFloat())
                output.add(positions[id + 1].toFloat())
                output.add(positions[id + 2].toFloat())
                output.add(nx.toFloat())
                output.add(ny.toFloat())
                output.add(nz.toFloat())
                output.add(rgb[0])
                output.add(rgb[1])
                output.add(rgb[2])
              }
            }
          }
          i += 3
        }
      }
    }
    require(output.isNotEmpty())
    val extent = max(hi[0] - lo[0], max(hi[1] - lo[1], hi[2] - lo[2]))
    val scale = if (extent > 0f) 2f / extent else 1f
    val array = output.toFloatArray()
    for (i in array.indices step 9) {
      for (axis in 0..2) {
        array[i + axis] = (array[i + axis] - (lo[axis] + hi[axis]) / 2f) * scale
      }
    }
    bottomY = (lo[1] - (lo[1] + hi[1]) / 2f) * scale
    vertexCount = array.size / 9
    modelBuffer = floats(array)
  }
}
