package com.biosys.cell

import android.content.Context

import android.security.keystore.KeyGenParameterSpec

import android.security.keystore.KeyProperties

import java.io.ByteArrayOutputStream

import java.security.KeyStore

import java.security.SecureRandom

import javax.crypto.Cipher

import javax.crypto.KeyGenerator

import javax.crypto.SecretKey

import javax.crypto.spec.GCMParameterSpec



import android.Manifest

import android.content.Intent

import android.content.pm.PackageManager

import android.media.AudioFormat

import android.media.AudioRecord

import android.media.MediaRecorder

import android.os.Build

import android.os.Bundle

import android.os.Handler

import android.os.Looper

import android.speech.RecognitionListener

import android.speech.RecognizerIntent

import android.speech.SpeechRecognizer

import android.util.Log

import androidx.core.app.ActivityCompat

import androidx.core.content.ContextCompat

import com.getcapacitor.JSObject

import com.getcapacitor.PermissionState

import com.getcapacitor.Plugin

import com.getcapacitor.PluginCall

import com.getcapacitor.annotation.CapacitorPlugin

import com.getcapacitor.annotation.Permission

import com.getcapacitor.annotation.PermissionCallback

import com.getcapacitor.PluginMethod



@CapacitorPlugin(

    name = "CapacitorPlugin",

    permissions = [

        Permission(

            alias = "microphone",

            strings = [Manifest.permission.RECORD_AUDIO]

        )

    ]

)

class CapacitorPluginPlugin : Plugin() {



    fun interface NativeMessageListener {
        fun onNativeMessage(name: String, payload: ByteArray)
    }

    companion object {
        private const val TAG = "CapacitorPlugin"

        @JvmStatic
        val nativeListeners = java.util.concurrent.CopyOnWriteArrayList<NativeMessageListener>()

        @JvmStatic
        fun addNativeMessageListener(listener: NativeMessageListener) {
            nativeListeners.add(listener)
        }

        @JvmStatic
        fun removeNativeMessageListener(listener: NativeMessageListener) {
            nativeListeners.remove(listener)
        }

        

        @JvmStatic

        var instance: CapacitorPluginPlugin? = null



        @JvmStatic

        var isHeadlessRunning: Boolean = false



        @Volatile

        var appContext: Context? = null

        

        @JvmStatic

        fun sendEvent(name: String, payload: ByteArray) {

            instance?.nativeSendEvent(name, payload) ?: Log.w(TAG, "Cannot sendEvent: instance is null")

        }



        // Device DB key: a per-device 32-byte random hex key, wrapped by an
        // AndroidKeyStore AES-256-GCM master key. Ciphertext + IV live in
        // private SharedPreferences; the plaintext key only exists in memory
        // long enough to be injected into the kernel as Storage.SetDbKey.
        private const val DB_KEY_ALIAS = "ridep2p_db_key_master"
        private const val DB_KEY_PREFS = "db_key_store"

        private fun getOrCreateMasterKey(): SecretKey {
            val keyStore = KeyStore.getInstance("AndroidKeyStore")
            keyStore.load(null)
            (keyStore.getEntry(DB_KEY_ALIAS, null) as? KeyStore.SecretKeyEntry)?.let {
                return it.secretKey
            }
            val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
            generator.init(
                KeyGenParameterSpec.Builder(
                    DB_KEY_ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                )
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build()
            )
            return generator.generateKey()
        }

        @JvmStatic
        fun getOrCreateDbKeyHex(context: Context): String? {
            return try {
                val prefs = context.getSharedPreferences(DB_KEY_PREFS, Context.MODE_PRIVATE)
                val masterKey = getOrCreateMasterKey()
                val storedCipher = prefs.getString("cipher_b64", null)
                val storedIv = prefs.getString("iv_b64", null)
                if (!storedCipher.isNullOrEmpty() && !storedIv.isNullOrEmpty()) {
                    val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                    cipher.init(
                        Cipher.DECRYPT_MODE, masterKey,
                        GCMParameterSpec(128, android.util.Base64.decode(storedIv, android.util.Base64.NO_WRAP))
                    )
                    val plain = cipher.doFinal(android.util.Base64.decode(storedCipher, android.util.Base64.NO_WRAP))
                    return String(plain, Charsets.UTF_8)
                }
                val random = ByteArray(32)
                SecureRandom().nextBytes(random)
                val hex = random.joinToString("") { "%02x".format(it) }
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                cipher.init(Cipher.ENCRYPT_MODE, masterKey)
                val encrypted = cipher.doFinal(hex.toByteArray(Charsets.UTF_8))
                prefs.edit()
                    .putString("cipher_b64", android.util.Base64.encodeToString(encrypted, android.util.Base64.NO_WRAP))
                    .putString("iv_b64", android.util.Base64.encodeToString(cipher.iv, android.util.Base64.NO_WRAP))
                    .apply()
                hex
            } catch (e: Exception) {
                Log.e(TAG, "getOrCreateDbKeyHex failed: ${e.message}")
                null
            }
        }

        @JvmStatic
        fun buildSetDbKeyPayload(keyHex: String): ByteArray {
            // Proto3 wire format, field 1 (string): 0x0A + varint length + UTF-8 bytes.
            val bytes = keyHex.toByteArray(Charsets.UTF_8)
            val out = ByteArrayOutputStream()
            out.write(0x0A)
            var len = bytes.size
            while (len >= 0x80) {
                out.write((len and 0x7F) or 0x80)
                len = len ushr 7
            }
            out.write(len)
            out.write(bytes)
            return out.toByteArray()
        }

        // Unwraps a Web.WebEvent envelope payload (proto field 1 = inner event name).
        // Returns null on any malformed, truncated, or overflowing input.
        private fun extractWebEventName(payload: ByteArray): String? {
            var pos = 0

            fun readVarint(): Long? {
                var result = 0L
                var shift = 0L
                while (true) {
                    if (pos >= payload.size || shift >= 64) return null
                    val byte = (payload[pos].toInt() and 0xFF).toLong()
                    pos++
                    result = result or ((byte and 0x7F) shl shift.toInt())
                    if (byte and 0x80 == 0L) return result
                    shift += 7
                }
            }

            while (pos < payload.size) {
                val tag = readVarint() ?: return null
                val fieldNumber = tag ushr 3
                val wireType = tag and 0x07
                if (fieldNumber == 0L) return null
                when (wireType) {
                    0L -> {
                        readVarint() ?: return null
                    }
                    1L -> {
                        if (8 > payload.size - pos) return null
                        pos += 8
                    }
                    2L -> {
                        val lenVal = readVarint() ?: return null
                        if (lenVal < 0L || lenVal > (payload.size - pos).toLong()) return null
                        val len = lenVal.toInt()
                        if (fieldNumber == 1L) {
                            return String(payload, pos, len, Charsets.UTF_8)
                        }
                        pos += len
                    }
                    5L -> {
                        if (4 > payload.size - pos) return null
                        pos += 4
                    }
                    else -> return null
                }
            }
            return null
        }

        private fun jsonBuildNumber(bytes: ByteArray): Int {
            return try {
                org.json.JSONObject(String(bytes, Charsets.UTF_8)).optInt("BUILD_NUMBER", -1)
            } catch (e: Exception) { -1 }
        }

        private fun sandboxBuildNumber(assetDir: String): Int {
            return try {
                val f = java.io.File(assetDir, "app/Global_Const.json")
                if (!f.exists()) -1 else jsonBuildNumber(f.readBytes())
            } catch (e: Exception) { -1 }
        }

        private fun seedBuildNumber(context: Context): Int {
            return try {
                context.assets.open("public/cell_assets.zip").use { ins ->
                    val zis = java.util.zip.ZipInputStream(ins)
                    var entry = zis.nextEntry
                    while (entry != null) {
                        if (entry.name == "app/Global_Const.json") {
                            val n = jsonBuildNumber(zis.readBytes())
                            zis.close()
                            return n
                        }
                        zis.closeEntry()
                        entry = zis.nextEntry
                    }
                    zis.close()
                }
                -1
            } catch (e: Exception) { -1 }
        }

        @JvmStatic

        fun extractAssets(context: Context): String {

            val assetDir = context.filesDir.absolutePath

            val versionCodeFile = java.io.File(assetDir, "bin/cell_apk_version")

            val currentVersionCode: Long = try {

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {

                    context.packageManager.getPackageInfo(context.packageName, 0).longVersionCode

                } else {

                    @Suppress("DEPRECATION")

                    context.packageManager.getPackageInfo(context.packageName, 0).versionCode.toLong()

                }

            } catch (e: Exception) { 0L }

            val storedVersionCode = versionCodeFile.takeIf { it.exists() }

                ?.readText()?.trim()?.toLongOrNull() ?: 0L

            if (storedVersionCode > 0L && currentVersionCode > storedVersionCode) {

                Log.i(TAG, "APK upgraded: versionCode $storedVersionCode -> $currentVersionCode, invalidating OTA etag")

                java.io.File(assetDir, "bin/cell_assets_etag.json").delete()

            }

            // Seed-wins rule: a bigger seed BUILD_NUMBER forces re-extraction
            // even when the OTA etag file exists (covers cover-install).
            val seedBuild = seedBuildNumber(context)

            val localBuild = sandboxBuildNumber(assetDir)

            Log.i(TAG, "Seed BUILD_NUMBER=$seedBuild sandbox BUILD_NUMBER=$localBuild")

            if (seedBuild > localBuild) {

                Log.i(TAG, "Seed is newer, invalidating OTA etag and re-extracting")

                java.io.File(assetDir, "bin/cell_assets_etag.json").delete()

            }



            try {

                val inputStream = context.assets.open("public/cell_assets.zip")

                val otaApplied = java.io.File(assetDir, "bin/cell_assets_etag.json").exists()



                if (otaApplied) {

                    Log.i(TAG, "Skip APK asset extraction: OTA-managed assets present")

                } else {

                    val zipInputStream = java.util.zip.ZipInputStream(inputStream)

                    var entry = zipInputStream.nextEntry

                    while (entry != null) {

                        val destFile = java.io.File(assetDir, entry.name)

                        if (entry.isDirectory) {

                            destFile.mkdirs()

                        } else {

                            destFile.parentFile?.mkdirs()

                            java.io.FileOutputStream(destFile).use { out ->

                                zipInputStream.copyTo(out)

                            }

                        }

                        zipInputStream.closeEntry()

                        entry = zipInputStream.nextEntry

                    }

                    zipInputStream.close()

                    Log.i(TAG, "Unzipped cell_assets.zip successfully to $assetDir")

                    versionCodeFile.parentFile?.mkdirs()

                    versionCodeFile.writeText(currentVersionCode.toString())

                }

                inputStream.close()

            } catch (e: Exception) {

                Log.w(TAG, "public/cell_assets.zip not found or failed to unzip", e)

            }

            // Ensure persistent user data directory exists even if zip omitted empty data/ entry
            java.io.File(assetDir, "data").mkdirs()

            return assetDir

        }



        @JvmStatic

        fun startHeadless(context: Context, path: String = "app/service.scxml"): Int {

            appContext = context.applicationContext

            val assetDir = extractAssets(context)

            if (instance == null) {

                instance = CapacitorPluginPlugin()

            }

            Log.i(TAG, "startHeadless: starting kernel with $path in $assetDir")

            val retCode = instance!!.nativeCreateInstance(instance!!, path, assetDir)

            if (retCode == 0) {
                val dbKey = getOrCreateDbKeyHex(context)
                if (dbKey != null) {
                    instance!!.nativeSendEvent("Storage.SetDbKey", buildSetDbKeyPayload(dbKey))
                } else {
                    Log.e(TAG, "startHeadless: failed to obtain device DB key, Storage.SetDbKey not sent")
                }
            }

            isHeadlessRunning = true

            Log.i(TAG, "startHeadless: kernel retCode=$retCode (reused=${retCode == 1})")

            return retCode

        }



        @JvmStatic

        fun stopHeadless() {

            if (isHeadlessRunning) {

                Log.i(TAG, "stopHeadless: destroying kernel instance")

                instance?.nativeDestroyInstance()

                isHeadlessRunning = false

            }

        }



        init {

            try {

                System.loadLibrary("Cell-jni")

                Log.i(TAG, "libCell-jni.so loaded successfully")

            } catch (e: Exception) {

                Log.e(TAG, "Failed to load libCell-jni.so: ${e.message}")

            }

        }

    }



    override fun load() {

        super.load()

        instance = this

    }



    private external fun nativeCreateInstance(instance: CapacitorPluginPlugin, path: String, assetPath: String): Int

    private external fun nativeSendEvent(name: String, payload: ByteArray)

    private external fun nativeDestroyInstance()



    @PluginMethod

    fun initialize(call: PluginCall) {

        appContext = context.applicationContext

        var path = call.getString("path") ?: "scxml/Root.scxml"

        val assetDir = extractAssets(context)

        

        val retCode = nativeCreateInstance(this, path, assetDir)

        if (retCode == 0) {
            val dbKey = getOrCreateDbKeyHex(context)
            if (dbKey != null) {
                nativeSendEvent("Storage.SetDbKey", buildSetDbKeyPayload(dbKey))
            } else {
                Log.e(TAG, "initialize: failed to obtain device DB key, Storage.SetDbKey not sent")
            }
        }

        val ret = JSObject()

        ret.put("reused", retCode == 1)

        call.resolve(ret)

    }



    @PluginMethod

    fun packetOut(call: PluginCall) {

        val name = call.getString("name") ?: ""

        val base64Payload = call.getString("payload") ?: ""

        val payload = try {

            android.util.Base64.decode(base64Payload, android.util.Base64.NO_WRAP)

        } catch (e: Exception) {

            ByteArray(0)

        }

        nativeSendEvent(name, payload)

        call.resolve()

    }



    @PluginMethod

    fun destroy(call: PluginCall) {

        nativeDestroyInstance()

        call.resolve()

    }



    @PluginMethod

    fun startForegroundService(call: PluginCall) {

        try {

            val intent = android.content.Intent()

            intent.setClassName("com.cell.p2p.rideshare", "com.cell.p2p.rideshare.P2PService")

            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {

                context.startForegroundService(intent)

            } else {

                context.startService(intent)

            }

            call.resolve()

        } catch (e: Exception) {

            call.reject("Failed to start P2PService: ${e.message}")

        }

    }



    @PluginMethod

    fun stopForegroundService(call: PluginCall) {

        try {

            val intent = android.content.Intent()

            intent.setClassName("com.cell.p2p.rideshare", "com.cell.p2p.rideshare.P2PService")

            context.stopService(intent)

            call.resolve()

        } catch (e: Exception) {

            call.reject("Failed to stop P2PService: ${e.message}")

        }

    }



    // Dedicated mic permission request: resolves only after the user answers

    // the system dialog, so the caller can countdown-then-record in one tap.

    @PluginMethod

    fun requestMicPermission(call: PluginCall) {

        if (getPermissionState("microphone") == PermissionState.GRANTED) {

            val ret = JSObject()

            ret.put("granted", true)

            call.resolve(ret)

        } else {

            requestPermissionForAlias("microphone", call, "micPermsCallback")

        }

    }



    @PermissionCallback

    private fun micPermsCallback(call: PluginCall) {

        val ret = JSObject()

        ret.put("granted", getPermissionState("microphone") == PermissionState.GRANTED)

        call.resolve(ret)

    }



    // AudioRecord state for native recording.

    private var audioRecord: AudioRecord? = null

    private var recordingThread: Thread? = null

    private var isRecording = false

    private var recordedSamples: FloatArray? = null



    @PluginMethod

    fun startRecording(call: PluginCall) {

        val mainHandler = Handler(Looper.getMainLooper())

        mainHandler.post {

            if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {

                ActivityCompat.requestPermissions(bridge.activity, arrayOf(Manifest.permission.RECORD_AUDIO), 1001)

                call.reject("RECORD_AUDIO permission not granted")

                return@post

            }



            val sampleRate = 16000

            val channelConfig = AudioFormat.CHANNEL_IN_MONO

            val audioFormat = AudioFormat.ENCODING_PCM_FLOAT

            val bufferSize = AudioRecord.getMinBufferSize(sampleRate, channelConfig, AudioFormat.ENCODING_PCM_16BIT) * 2



            try {

                audioRecord = AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, sampleRate, channelConfig, audioFormat, bufferSize)

                if (audioRecord?.state != AudioRecord.STATE_INITIALIZED) {

                    call.reject("AudioRecord failed to initialize")

                    return@post

                }



                val samples = mutableListOf<Float>()

                isRecording = true

                audioRecord?.startRecording()



                recordingThread = Thread {

                    Log.i(TAG, "AudioRecord: recording started")

                    val readBuffer = FloatArray(4096)

                    while (isRecording) {

                        val read = audioRecord?.read(readBuffer, 0, readBuffer.size, AudioRecord.READ_NON_BLOCKING) ?: 0

                        if (read > 0) {

                            for (i in 0 until read) samples.add(readBuffer[i])

                        }

                        Thread.sleep(10)

                    }

                    recordedSamples = samples.toFloatArray()

                    Log.i(TAG, "AudioRecord: recording stopped, samples=${recordedSamples?.size}")

                }.also { it.start() }



                call.resolve()

            } catch (e: Exception) {

                Log.e(TAG, "AudioRecord start failed: ${e.message}")

                call.reject("AudioRecord start failed: ${e.message}")

            }

        }

    }



    @PluginMethod

    fun stopRecording(call: PluginCall) {

        isRecording = false

        recordingThread?.join(2000)

        recordingThread = null



        val samples = recordedSamples

        recordedSamples = null



        audioRecord?.stop()

        audioRecord?.release()

        audioRecord = null



        val ret = JSObject()

        if (samples != null && samples.isNotEmpty()) {

            val arr = com.getcapacitor.JSArray()

            for (s in samples) arr.put(s.toDouble())

            ret.put("audioData", arr)

            Log.i(TAG, "stopRecording: returning ${samples.size} samples")

        } else {

            ret.put("audioData", com.getcapacitor.JSArray())

            Log.w(TAG, "stopRecording: no samples captured")

        }

        call.resolve(ret)

    }



    @PluginMethod

    fun speechRecognize(call: PluginCall) {

        val lang = call.getString("lang") ?: "zh-TW"

        val speakDurationMs = call.getInt("speakDurationMs") ?: call.getInt("durationMs") ?: 4000



        val mainHandler = Handler(Looper.getMainLooper())



        mainHandler.post {

            if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {

                ActivityCompat.requestPermissions(bridge.activity, arrayOf(Manifest.permission.RECORD_AUDIO), 1001)

                call.reject("RECORD_AUDIO permission not granted")

                return@post

            }



            if (!SpeechRecognizer.isRecognitionAvailable(context)) {

                call.reject("Speech recognition not available on this device")

                return@post

            }



            val recognizer = SpeechRecognizer.createSpeechRecognizer(context)

            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {

                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)

                putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang)

                putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, lang)

                putExtra(RecognizerIntent.EXTRA_ONLY_RETURN_LANGUAGE_PREFERENCE, lang)

                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false)

                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)

            }



            var resolved = false

            var speechStarted = false



            recognizer.setRecognitionListener(object : RecognitionListener {

                override fun onReadyForSpeech(params: Bundle?) {

                    Log.d(TAG, "STT: ready for speech")

                }

                override fun onBeginningOfSpeech() {

                    speechStarted = true

                    Log.d(TAG, "STT: speech started")

                }

                override fun onRmsChanged(rmsdB: Float) {}

                override fun onBufferReceived(buffer: ByteArray?) {}

                override fun onEndOfSpeech() {

                    Log.d(TAG, "STT: speech ended")

                }

                override fun onError(error: Int) {

                    if (resolved) return

                    resolved = true

                    val msg = when (error) {

                        SpeechRecognizer.ERROR_NO_MATCH -> "no_match"

                        SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "timeout"

                        SpeechRecognizer.ERROR_AUDIO -> "audio_error"

                        SpeechRecognizer.ERROR_CLIENT -> "client_error"

                        SpeechRecognizer.ERROR_SERVER -> "server_error"

                        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "busy"

                        else -> "error_$error"

                    }

                    Log.w(TAG, "STT error: $msg (speechStarted=$speechStarted)")

                    val ret = JSObject()

                    ret.put("text", "")

                    call.resolve(ret)

                    recognizer.destroy()

                }

                override fun onResults(results: Bundle?) {

                    if (resolved) return

                    resolved = true

                    val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)

                    val text = matches?.firstOrNull() ?: ""

                    Log.d(TAG, "STT result: '$text' (speechStarted=$speechStarted)")

                    val ret = JSObject()

                    ret.put("text", text)

                    call.resolve(ret)

                    recognizer.destroy()

                }

                override fun onPartialResults(partialResults: Bundle?) {}

                override fun onEvent(eventType: Int, params: Bundle?) {}

            })



            Log.i(TAG, "STT: starting listen, lang=$lang, speakDurationMs=$speakDurationMs")

            recognizer.startListening(intent)



            val maxWaitMs = 10000L + speakDurationMs.toLong()

            mainHandler.postDelayed({

                if (!resolved) {

                    resolved = true

                    Log.w(TAG, "STT: safety timeout fired (speechStarted=$speechStarted)")

                    recognizer.stopListening()

                    recognizer.destroy()

                    val ret = JSObject()

                    ret.put("text", "")

                    call.resolve(ret)

                }

            }, maxWaitMs)

        }

    }



    // Called by JNI
    fun onMessage(name: String, payload: ByteArray) {
        // Intercept device-key requests from the kernel: reply natively on a
        // background thread, never forward to WebView listeners. Pathway events
        // arrive wrapped in a Web.WebEvent envelope, so unwrap field 1 here.
        val isRequestDbKey = (name == "Storage.RequestDbKey") ||
            (name == "Web.WebEvent" && extractWebEventName(payload) == "Storage.RequestDbKey")
        if (isRequestDbKey) {
            val ctx = appContext ?: context.applicationContext
            if (ctx != null) {
                Thread {
                    val dbKey = getOrCreateDbKeyHex(ctx)
                    if (dbKey != null) {
                        nativeSendEvent("Storage.SetDbKey", buildSetDbKeyPayload(dbKey))
                        Log.i(TAG, "Handled Storage.RequestDbKey -> sent Storage.SetDbKey")
                    } else {
                        Log.e(TAG, "Handled Storage.RequestDbKey -> failed to obtain device DB key")
                    }
                }.start()
            } else {
                Log.e(TAG, "Handled Storage.RequestDbKey -> appContext is null")
            }
            return
        }

        for (listener in nativeListeners) {
            try {
                listener.onNativeMessage(name, payload)
            } catch (e: Exception) {
                Log.e(TAG, "NativeMessageListener error: ${e.message}", e)
            }
        }

        val ret = JSObject()

        ret.put("name", name)

        ret.put("payload", android.util.Base64.encodeToString(payload, android.util.Base64.NO_WRAP))

        try {

            notifyListeners("packetIn", ret)

        } catch (e: Exception) {

            // In headless mode without WebView/Bridge, notifyListeners may safely be ignored

        }

    }

}

