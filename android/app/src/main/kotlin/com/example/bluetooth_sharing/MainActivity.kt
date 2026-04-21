package com.example.bluetooth_sharing

import android.bluetooth.*
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodCall
import java.io.*
import java.util.*

class MainActivity : FlutterActivity() {

    private val CHANNEL = "bluetooth_channel"
    private lateinit var channel: MethodChannel
    private val bluetoothAdapter: BluetoothAdapter? = BluetoothAdapter.getDefaultAdapter()

    private var upstreamSocket: BluetoothSocket? = null
    private var downstreamSocket: BluetoothSocket? = null
    private var downstreamOut: OutputStream? = null

    private val UUID_STRING = "00001101-0000-1000-8000-00805F9B34FB"
    private val CHUNK_SIZE = 4096

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)

        startServer()

        channel.setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
            when (call.method) {

                // ── Paired devices ─────────────────────────────────────────
                "getPairedDevices" -> {
                    debugLog("getPairedDevices called")
                    val list = ArrayList<HashMap<String, String>>()
                    bluetoothAdapter?.bondedDevices?.forEach {
                        val map = HashMap<String, String>()
                        map["name"] = it.name ?: "Unknown"
                        map["address"] = it.address
                        list.add(map)
                        debugLog("  Paired: ${it.name} (${it.address})")
                    }
                    debugLog("Total paired: ${list.size}")
                    result.success(list)
                }

                // ── Get this device's BT name ──────────────────────────────
                "getLocalName" -> {
                    val name = bluetoothAdapter?.name ?: "Unknown"
                    debugLog("getLocalName → $name")
                    result.success(name)
                }

                // ── Connect to a downstream device ─────────────────────────
                "connectDevice" -> {
                    val address = call.argument<String>("address")
                    debugLog("connectDevice → $address")
                    Thread {
                        try {
                            downstreamSocket?.close()
                            debugLog("Previous downstream socket closed")

                            val device = bluetoothAdapter?.getRemoteDevice(address!!)
                            bluetoothAdapter?.cancelDiscovery()
                            debugLog("Connecting RFCOMM to ${device?.name} ($address)...")

                            val sock = device?.createRfcommSocketToServiceRecord(
                                UUID.fromString(UUID_STRING)
                            )
                            sock?.connect()
                            downstreamSocket = sock
                            downstreamOut = sock?.outputStream

                            debugLog("Connected downstream ✓ → ${device?.name} ($address)")
                            runOnUiThread { result.success(true) }

                        } catch (e: Exception) {
                            debugLog("connectDevice FAILED: ${e.message}")
                            runOnUiThread { result.error("ERROR", e.message, null) }
                        }
                    }.start()
                }

                // ── Disconnect downstream ──────────────────────────────────
                "disconnect" -> {
                    debugLog("disconnect called")
                    try {
                        downstreamSocket?.close()
                        debugLog("Downstream socket closed")
                    } catch (e: Exception) {
                        debugLog("disconnect error: ${e.message}")
                    }
                    downstreamSocket = null
                    downstreamOut = null
                    result.success(true)
                }

                // ── Send a text message downstream ─────────────────────────
                "sendChainMessage" -> {
                    val chain = call.argument<String>("chain")
                    val message = call.argument<String>("message")
                    debugLog("sendChainMessage chain=[$chain] msg=$message")
                    try {
                        if (downstreamOut == null) {
                            debugLog("sendChainMessage ERROR: no downstream connection")
                            result.error("NO_CONNECTION", "Not connected to any device", null)
                            return@setMethodCallHandler
                        }
                        val wire = "CHAIN_MSG:$chain:$message\n"
                        downstreamOut?.write(wire.toByteArray())
                        downstreamOut?.flush()
                        debugLog("Message sent (${wire.length} bytes)")
                        result.success(true)
                    } catch (e: Exception) {
                        debugLog("sendChainMessage ERROR: ${e.message}")
                        result.error("SEND_ERROR", e.message, null)
                    }
                }

                // ── Send a new file downstream (originate) ─────────────────
                "sendChainFile" -> {
                    val chain = call.argument<String>("chain")
                    val path = call.argument<String>("path")
                    debugLog("sendChainFile chain=[$chain] path=$path")
                    Thread {
                        try {
                            if (downstreamOut == null) {
                                debugLog("sendChainFile ERROR: no downstream connection")
                                runOnUiThread {
                                    result.error("NO_CONNECTION", "Not connected to any device", null)
                                }
                                return@Thread
                            }
                            val file = File(path!!)
                            if (!file.exists()) {
                                debugLog("sendChainFile ERROR: file not found at $path")
                                runOnUiThread {
                                    result.error("FILE_NOT_FOUND", "File not found: $path", null)
                                }
                                return@Thread
                            }
                            val bytes = file.readBytes()
                            debugLog("File read: ${file.name} (${bytes.size} bytes)")

                            val header = "CHAIN_FILE:$chain:${file.name}:${bytes.size}\n"
                            downstreamOut?.write(header.toByteArray())
                            downstreamOut?.flush()
                            debugLog("File header sent: $header".trim())

                            sendFileInChunks(bytes, file.name)
                            runOnUiThread { result.success(true) }

                        } catch (e: Exception) {
                            debugLog("sendChainFile ERROR: ${e.message}")
                            runOnUiThread { result.error("FILE_ERROR", e.message, null) }
                        }
                    }.start()
                }

                // ── Forward a cached file downstream ───────────────────────
                "forwardChainFile" -> {
                    val chain = call.argument<String>("chain")
                    val filename = call.argument<String>("filename")
                    debugLog("forwardChainFile chain=[$chain] file=$filename")
                    Thread {
                        try {
                            if (downstreamOut == null) {
                                debugLog("forwardChainFile ERROR: no downstream connection")
                                runOnUiThread {
                                    result.error("NO_CONNECTION", "Not connected to any device", null)
                                }
                                return@Thread
                            }
                            val file = File(getReceiveDir(), filename!!)
                            if (!file.exists()) {
                                debugLog("forwardChainFile ERROR: cached file not found: ${file.absolutePath}")
                                runOnUiThread {
                                    result.error("FILE_NOT_FOUND", "Cached file not found: $filename", null)
                                }
                                return@Thread
                            }
                            val bytes = file.readBytes()
                            debugLog("Cached file read: $filename (${bytes.size} bytes)")

                            val header = "CHAIN_FILE:$chain:${file.name}:${bytes.size}\n"
                            downstreamOut?.write(header.toByteArray())
                            downstreamOut?.flush()
                            debugLog("Forward header sent: $header".trim())

                            sendFileInChunks(bytes, file.name)
                            runOnUiThread { result.success(true) }

                        } catch (e: Exception) {
                            debugLog("forwardChainFile ERROR: ${e.message}")
                            runOnUiThread { result.error("FWD_ERROR", e.message, null) }
                        }
                    }.start()
                }

                else -> {
                    debugLog("Unknown method: ${call.method}")
                    result.notImplemented()
                }
            }
        }
    }

    // ── Chunked file sender with per-chunk progress events ───────────────────

    private fun sendFileInChunks(bytes: ByteArray, filename: String) {
        val total = bytes.size
        var sent = 0
        debugLog("Starting chunked send: $filename | total=$total bytes | chunkSize=$CHUNK_SIZE")

        while (sent < total) {
            val end = minOf(sent + CHUNK_SIZE, total)
            downstreamOut?.write(bytes, sent, end - sent)
            downstreamOut?.flush()
            sent = end

            val progress = (sent * 100) / total
            val bytesSentSnapshot = sent  // capture for lambda

            runOnUiThread {
                channel.invokeMethod(
                    "onSendProgress", mapOf(
                        "filename" to filename,
                        "bytesSent" to bytesSentSnapshot,
                        "totalBytes" to total,
                        "progress" to progress,
                    )
                )
            }
        }

        debugLog("Send complete: $filename ($total bytes in ${(total + CHUNK_SIZE - 1) / CHUNK_SIZE} chunks)")
        runOnUiThread {
            channel.invokeMethod("onSendComplete", mapOf("filename" to filename))
        }
    }

    // ── Server: always listening for an upstream connection ──────────────────

    private fun startServer() {
        Thread {
            while (true) {  // restart server after each accepted connection
                try {
                    debugLog("Server: opening RFCOMM listener...")
                    val serverSocket = bluetoothAdapter?.listenUsingRfcommWithServiceRecord(
                        "ChainRelayApp", UUID.fromString(UUID_STRING)
                    )
                    debugLog("Server: waiting for upstream connection...")
                    val sock = serverSocket?.accept()   // blocks until connected
                    serverSocket?.close()               // stop accepting more (one upstream at a time)

                    val remoteName = sock?.remoteDevice?.name ?: "Unknown"
                    val remoteAddr = sock?.remoteDevice?.address ?: "?"
                    debugLog("Server: upstream connected from $remoteName ($remoteAddr)")

                    // Close previous upstream if any
                    try { upstreamSocket?.close() } catch (_: Exception) {}
                    upstreamSocket = sock

                    startListening(sock?.inputStream)

                } catch (e: Exception) {
                    debugLog("startServer ERROR: ${e.message}")
                    // Brief pause before restarting the listener to avoid tight loop on error
                    Thread.sleep(2000)
                }
            }
        }.start()
    }

    // ── Listener: parse incoming CHAIN_MSG and CHAIN_FILE packets ────────────

    private fun startListening(stream: InputStream?) {
        Thread {
            debugLog("Listener thread started")
            try {
                // Use a DataInputStream so we can switch between
                // readLine() for headers and raw read() for file bytes
                val dis = DataInputStream(BufferedInputStream(stream))
                val headerBuf = StringBuilder()

                while (true) {
                    // Read header byte by byte until '\n'
                    headerBuf.clear()
                    while (true) {
                        val b = dis.read()
                        if (b == -1) {
                            debugLog("Listener: stream ended (EOF)")
                            return@Thread
                        }
                        if (b == '\n'.code) break
                        headerBuf.append(b.toChar())
                    }
                    val header = headerBuf.toString().trim()
                    if (header.isEmpty()) continue
                    debugLog("Listener rx header: $header")

                    when {
                        // ── Text message ──────────────────────────────────
                        header.startsWith("CHAIN_MSG:") -> {
                            val body = header.removePrefix("CHAIN_MSG:")
                            val colonIdx = body.indexOf(':')
                            val chain = if (colonIdx >= 0) body.substring(0, colonIdx) else body
                            val message = if (colonIdx >= 0) body.substring(colonIdx + 1) else ""
                            debugLog("MSG  chain=[$chain] payload=$message")
                            runOnUiThread {
                                channel.invokeMethod(
                                    "onChainMessage", mapOf(
                                        "chain" to chain,
                                        "message" to message
                                    )
                                )
                            }
                        }

                        // ── File packet ───────────────────────────────────
                        header.startsWith("CHAIN_FILE:") -> {
                            val body = header.removePrefix("CHAIN_FILE:")
                            // Format: <chain>:<filename>:<size>
                            // chain itself may contain '→' but NOT ':', so split limit=3 is safe
                            val parts = body.split(":", limit = 3)
                            val chain    = parts.getOrElse(0) { "" }
                            val filename = parts.getOrElse(1) { "unknown" }
                            val size     = parts.getOrElse(2) { "0" }.trim().toIntOrNull() ?: 0

                            debugLog("FILE chain=[$chain] name=$filename size=$size bytes")

                            if (size <= 0) {
                                debugLog("FILE ERROR: invalid size ($size), skipping")
                                continue
                            }

                            // Read exactly `size` bytes
                            val fileBuffer = ByteArray(size)
                            var totalRead = 0
                            while (totalRead < size) {
                                val r = dis.read(fileBuffer, totalRead, size - totalRead)
                                if (r == -1) {
                                    debugLog("FILE ERROR: stream ended after $totalRead/$size bytes")
                                    break
                                }
                                totalRead += r
                                val pct = (totalRead * 100) / size
                                debugLog("FILE rx progress: $totalRead/$size bytes ($pct%)")
                            }

                            if (totalRead < size) {
                                debugLog("FILE WARNING: incomplete receive ($totalRead/$size)")
                            }

                            val savedFile = File(getReceiveDir(), filename)
                            savedFile.writeBytes(
                                if (totalRead == size) fileBuffer
                                else fileBuffer.copyOf(totalRead)
                            )
                            debugLog("FILE saved → ${savedFile.absolutePath}")

                            runOnUiThread {
                                channel.invokeMethod(
                                    "onChainFile", mapOf(
                                        "chain" to chain,
                                        "savedPath" to savedFile.absolutePath
                                    )
                                )
                            }
                        }

                        else -> debugLog("Listener: unknown header, ignoring: $header")
                    }
                }

            } catch (e: Exception) {
                debugLog("Listener ERROR: ${e.message}")
                e.printStackTrace()
            } finally {
                debugLog("Listener thread exiting — upstream may reconnect")
            }
        }.start()
    }

    // ── Debug logger ─────────────────────────────────────────────────────────

    private fun debugLog(msg: String) {
        val ts = java.text.SimpleDateFormat("HH:mm:ss.SSS", java.util.Locale.getDefault())
            .format(java.util.Date())
        val line = "[BT] $ts  $msg"
        android.util.Log.d("ChainRelay", msg)  // visible in: adb logcat -s ChainRelay
        runOnUiThread {
            channel.invokeMethod("onDebugLog", line)
        }
    }

    private fun getReceiveDir(): File {
        // Saves to: /storage/emulated/0/Download/ChainRelay/
        val dir = File(
            android.os.Environment.getExternalStoragePublicDirectory(
                android.os.Environment.DIRECTORY_DOWNLOADS
            ),
            "ChainRelay"   // ← change this to whatever folder name you want
        )
        if (!dir.exists()) {
            dir.mkdirs()
            debugLog("Created receive directory: ${dir.absolutePath}")
        }
        return dir
    }
}