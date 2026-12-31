package com.shulexpert.shule_xpert

import android.media.AudioAttributes
import android.media.MediaPlayer
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale

/// Must be a FragmentActivity so local_auth can show the biometric prompt.
class MainActivity : FlutterFragmentActivity() {
  private var pronunciationPlayer: MediaPlayer? = null
  private var pendingResult: MethodChannel.Result? = null
  private var tts: TextToSpeech? = null
  private var ttsReady = false
  private var ttsInitializing = false
  private var pendingSpeech: (() -> Unit)? = null
  private var pendingSpeechResult: MethodChannel.Result? = null

  private fun releasePronunciation() {
    pronunciationPlayer?.release()
    pronunciationPlayer = null
    pendingResult?.success(null)
    pendingResult = null
    tts?.stop()
    pendingSpeech = null
    pendingSpeechResult?.success(null)
    pendingSpeechResult = null
  }

  private fun speak(text: String, language: String, result: MethodChannel.Result) {
    val engine = tts
    if (engine == null || !ttsReady) {
      result.error("tts_unavailable", "Speech is unavailable", null)
      return
    }
    val locale = Locale.forLanguageTag(language)
    val available = engine.setLanguage(locale)
    if (available == TextToSpeech.LANG_MISSING_DATA ||
        available == TextToSpeech.LANG_NOT_SUPPORTED) {
      result.error("tts_unavailable", "Language is unavailable", null)
      return
    }
    val status = engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "dictionary")
    if (status == TextToSpeech.SUCCESS) {
      result.success(null)
    } else {
      result.error("tts_unavailable", "Unable to speak", null)
    }
  }

  private val appUpdateManager by lazy {
    com.google.android.play.core.appupdate.AppUpdateManagerFactory.create(applicationContext)
  }
  private var updateResult: MethodChannel.Result? = null
  private val updateLauncher = registerForActivityResult(
    androidx.activity.result.contract.ActivityResultContracts.StartIntentSenderForResult()
  ) { activityResult ->
    val result = updateResult
    updateResult = null
    result?.success(
      when (activityResult.resultCode) {
        android.app.Activity.RESULT_OK -> "accepted"
        android.app.Activity.RESULT_CANCELED -> "cancelled"
        else -> "failed"
      }
    )
  }

  private fun finishUpdate(result: MethodChannel.Result, status: String) {
    if (updateResult === result) updateResult = null
    result.success(status)
  }

  private fun configureUpdates(flutterEngine: FlutterEngine) {
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "shule_xpert/app_update")
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "check" -> {
            try {
              appUpdateManager.appUpdateInfo
                .addOnSuccessListener { info ->
                  val availability = info.updateAvailability()
                  val available =
                    availability == com.google.android.play.core.install.model.UpdateAvailability.UPDATE_AVAILABLE ||
                    availability == com.google.android.play.core.install.model.UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS
                  result.success(
                    mapOf(
                      "available" to available,
                      "versionCode" to info.availableVersionCode(),
                      "priority" to info.updatePriority()
                    )
                  )
                }
                .addOnFailureListener { result.success(mapOf("available" to false)) }
            } catch (e: Exception) {
              result.success(mapOf("available" to false))
            }
          }
          "start" -> {
            if (updateResult != null) {
              result.success("busy")
            } else {
              updateResult = result
              try {
                appUpdateManager.appUpdateInfo
                  .addOnSuccessListener { info ->
                    if (updateResult === result) {
                      try {
                        val immediate = com.google.android.play.core.install.model.AppUpdateType.IMMEDIATE
                        val availability = info.updateAvailability()
                        val available =
                          availability == com.google.android.play.core.install.model.UpdateAvailability.UPDATE_AVAILABLE ||
                          availability == com.google.android.play.core.install.model.UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS
                        if (available && info.isUpdateTypeAllowed(immediate)) {
                          val started = appUpdateManager.startUpdateFlowForResult(
                            info,
                            updateLauncher,
                            com.google.android.play.core.appupdate.AppUpdateOptions.newBuilder(immediate).build()
                          )
                          if (!started) finishUpdate(result, "failed")
                        } else {
                          finishUpdate(result, "failed")
                        }
                      } catch (e: Exception) {
                        finishUpdate(result, "failed")
                      }
                    }
                  }
                  .addOnFailureListener {
                    if (updateResult === result) finishUpdate(result, "failed")
                  }
              } catch (e: Exception) {
                finishUpdate(result, "failed")
              }
            }
          }
          else -> result.notImplemented()
        }
      }
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    configureUpdates(flutterEngine)
    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      "shule_xpert/ar"
    ).setMethodCallHandler { call, result ->
      if (call.method != "open") {
        result.notImplemented()
      } else {
        val args = call.arguments as? Map<*, *>
        val model = args?.get("model") as? String
        if (model == null || !Regex("^assets/models/[a-z_]+\\.glb$").matches(model)) {
          result.error("invalid_model", "Unable to open this 3D model.", null)
        } else {
          val availability = com.google.ar.core.ArCoreApk.getInstance().checkAvailability(this)
          if (availability == com.google.ar.core.ArCoreApk.Availability.UNSUPPORTED_DEVICE_NOT_CAPABLE) {
            result.error(
              "unsupported",
              "This device does not support Google ARCore. You can still rotate and zoom the 3D model here.",
              null
            )
          } else {
            try {
              val hidden = ArrayList<String>()
              (args?.get("hidden") as? List<*>)?.forEach {
                if (it is String) hidden.add(it)
              }
              val generated = args?.get("data") as? ByteArray
              if (generated != null) {
                File(cacheDir, "explorer_generated.glb").writeBytes(generated)
              }
              startActivity(
                android.content.Intent(this, ExplorerArActivity::class.java).apply {
                  putExtra("model", model)
                  putExtra("generated", generated != null)
                  putExtra("title", args?.get("title") as? String ?: "")
                  putStringArrayListExtra("hidden", hidden)
                }
              )
              result.success(null)
            } catch (e: Exception) {
              result.error("ar_unavailable", e.localizedMessage, null)
            }
          }
        }
      }
    }
    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      "shule_xpert/dictionary_audio"
    ).setMethodCallHandler { call, result ->
      when (call.method) {
        "play" -> {
          releasePronunciation()
          val args = call.arguments as? Map<*, *>
          val bytes = args?.get("bytes") as? ByteArray
          if (bytes == null || bytes.isEmpty()) {
            result.error("invalid_audio", "Missing pronunciation audio", null)
          } else {
            pendingResult = result
            try {
              val extension = (args?.get("extension") as? String) ?: "mp3"
              val file = File(cacheDir, "dictionary_pronunciation.$extension")
              file.writeBytes(bytes)
              val player = MediaPlayer()
              pronunciationPlayer = player
              player.setAudioAttributes(
                AudioAttributes.Builder()
                  .setUsage(AudioAttributes.USAGE_MEDIA)
                  .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                  .build()
              )
              player.setDataSource(file.absolutePath)
              player.setOnPreparedListener {
                pendingResult?.success(null)
                pendingResult = null
                it.start()
              }
              player.setOnCompletionListener { releasePronunciation() }
              player.setOnErrorListener { _, _, _ ->
                pendingResult?.error("playback_failed", "Unable to play pronunciation", null)
                pendingResult = null
                releasePronunciation()
                true
              }
              player.prepareAsync()
            } catch (e: Exception) {
              pendingResult?.error("playback_failed", e.message, null)
              pendingResult = null
              releasePronunciation()
            }
          }
        }
        "speak" -> {
          releasePronunciation()
          val args = call.arguments as? Map<*, *>
          val text = args?.get("text") as? String ?: ""
          val language = args?.get("language") as? String ?: "en-US"
          if (ttsReady) {
            speak(text, language, result)
          } else {
            pendingSpeechResult = result
            pendingSpeech = {
              pendingSpeechResult = null
              speak(text, language, result)
            }
            if (!ttsInitializing) {
              ttsInitializing = true
              tts = TextToSpeech(applicationContext) { status ->
                runOnUiThread {
                  ttsInitializing = false
                  ttsReady = status == TextToSpeech.SUCCESS
                  val action = pendingSpeech
                  pendingSpeech = null
                  action?.invoke()
                  if (!ttsReady) {
                    tts?.shutdown()
                    tts = null
                  }
                }
              }
            }
          }
        }
        "stop" -> {
          releasePronunciation()
          result.success(null)
        }
        else -> result.notImplemented()
      }
    }
  }

  override fun onStop() {
    releasePronunciation()
    super.onStop()
  }

  override fun onDestroy() {
    updateResult?.success("cancelled")
    updateResult = null
    releasePronunciation()
    tts?.shutdown()
    tts = null
    super.onDestroy()
  }
}
