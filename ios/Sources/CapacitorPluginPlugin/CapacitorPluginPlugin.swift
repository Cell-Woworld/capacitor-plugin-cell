import Foundation
import Darwin
import Security
import Capacitor
import ZIPFoundation
import Speech
import AVFoundation
import WebKit
import CKernel

@objc(CapacitorPluginPlugin)
public class CapacitorPluginPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "CapacitorPluginPlugin"
    public let jsName = "CapacitorPlugin"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "initialize",         returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "destroy",            returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "packetOut",          returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "startForegroundService", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stopForegroundService",  returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "startRecording",     returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stopRecording",      returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "requestMicPermission", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "speechRecognize",    returnType: CAPPluginReturnPromise),
    ]

    // Weak ref storage for C callback trampoline
    private static weak var sharedInstance: CapacitorPluginPlugin?

    // Framework-wide viewport/overscroll guard injected at documentStart so
    // every Cell project is protected without editing its own index.html.
    // Upserts the existing viewport meta (never duplicates it) and applies
    // a minimal overscroll CSS guard.
    private static let viewportGuardJS = """
    (function () {
      var content = 'width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover';
      var applied = false;
      function apply() {
        if (applied) { return; }
        var head = document.head || document.documentElement;
        if (!head) { return; }
        applied = true;
        var meta = document.querySelector('meta[name="viewport"]');
        if (meta) {
          meta.setAttribute('content', content);
        } else {
          meta = document.createElement('meta');
          meta.setAttribute('name', 'viewport');
          meta.setAttribute('content', content);
          head.appendChild(meta);
        }
        var style = document.createElement('style');
        style.textContent = 'html, body { height: 100%; width: 100%; overflow: hidden; overscroll-behavior: none; }';
        head.appendChild(style);
        document.removeEventListener('DOMContentLoaded', apply);
      }
      apply();
      if (!applied) { document.addEventListener('DOMContentLoaded', apply); }
    })();
    """

    public override func load() {
        super.load()
        // Framework-wide viewport guard injected at documentStart so every Cell
        // project gets pinch-zoom protection without editing its own index.html.
        // Scroll/background behavior is controlled per-project via
        // capacitor.config.ts (ios.scrollEnabled / ios.backgroundColor).
        guard let webView = webView else { return }
        let script = WKUserScript(
            source: Self.viewportGuardJS,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true)
        webView.configuration.userContentController.addUserScript(script)
    }

    // Seed-wins helpers: compare BUILD_NUMBER inside the embedded seed zip
    // against the sandbox copy. Returns -1 when unreadable.
    private static func jsonBuildNumber(_ data: Data) -> Int {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let n = json["BUILD_NUMBER"] as? Int else { return -1 }
        return n
    }

    private static func seedBuildNumber(archive: Archive) -> Int {
        guard let entry = archive["app/Global_Const.json"] else { return -1 }
        var result = -1
        do {
            _ = try archive.extract(entry) { result = jsonBuildNumber($0) }
        } catch {
            print("[CapacitorPlugin] Warning reading seed BUILD_NUMBER: \(error.localizedDescription)")
        }
        return result
    }

    private static func sandboxBuildNumber(docsDir: URL) -> Int {
        let url = docsDir.appendingPathComponent("app/Global_Const.json")
        guard let data = try? Data(contentsOf: url) else { return -1 }
        return jsonBuildNumber(data)
    }

    // Device DB key: per-device 32-byte random hex key stored in the Keychain
    // (this-device-only). Read at kernel creation and injected in memory only.
    private static func getOrCreateDbKeyHex() -> String? {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.biosys.cell.dbkey",
            kSecAttrAccount as String: "device_db_key",
        ]
        var readQuery = baseQuery
        readQuery[kSecReturnData as String] = true
        readQuery[kSecMatchLimit as String] = kSecMatchLimitOne

        func readExisting() -> (OSStatus, String?) {
            var item: CFTypeRef?
            let status = SecItemCopyMatching(readQuery as CFDictionary, &item)
            if status == errSecSuccess {
                guard let data = item as? Data,
                      let hex = String(data: data, encoding: .utf8),
                      !hex.isEmpty else {
                    return (status, nil)
                }
                return (status, hex)
            }
            return (status, nil)
        }

        let (copyStatus, existingHex) = readExisting()
        if copyStatus == errSecSuccess {
            if let hex = existingHex {
                return hex
            }
            print("[CapacitorPlugin] Keychain db key entry is empty or invalid UTF-8")
            return nil
        }
        guard copyStatus == errSecItemNotFound else {
            print("[CapacitorPlugin] SecItemCopyMatching db key failed: \(copyStatus)")
            return nil
        }

        var randomBytes = [UInt8](repeating: 0, count: 32)
        let genStatus = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        guard genStatus == errSecSuccess else {
            print("[CapacitorPlugin] SecRandomCopyBytes failed: \(genStatus)")
            return nil
        }
        let hex = randomBytes.map { String(format: "%02x", $0) }.joined()
        var addQuery = baseQuery
        addQuery[kSecValueData as String] = Data(hex.utf8)
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecSuccess {
            return hex
        }
        if addStatus == errSecDuplicateItem {
            let (retryStatus, retryHex) = readExisting()
            if retryStatus == errSecSuccess, let persisted = retryHex {
                return persisted
            }
            print("[CapacitorPlugin] Keychain db key duplicate reread failed: \(retryStatus)")
            return nil
        }
        print("[CapacitorPlugin] SecItemAdd db key failed: \(addStatus)")
        return nil
    }

    private static func buildSetDbKeyPayload(_ keyHex: String) -> Data {
        // Proto3 wire format, field 1 (string): 0x0A + varint length + UTF-8 bytes.
        let bytes = [UInt8](keyHex.utf8)
        var data = Data([0x0A])
        var len = bytes.count
        while len >= 0x80 {
            data.append(UInt8((len & 0x7F) | 0x80))
            len >>= 7
        }
        data.append(UInt8(len))
        data.append(contentsOf: bytes)
        return data
    }

    // Unwraps a Web.WebEvent envelope payload (proto field 1 = inner event name).
    // Returns nil on any malformed, truncated, or overflowing input.
    private static func extractWebEventName(_ payload: UnsafeRawPointer?, size: Int32) -> String? {
        guard let payload = payload, size > 0 else { return nil }
        let buffer = UnsafeRawBufferPointer(start: payload, count: Int(size))
        let count = buffer.count
        var pos = 0

        func readVarint() -> UInt64? {
            var result: UInt64 = 0
            var shift: UInt64 = 0
            while true {
                guard pos < count, shift < 64 else { return nil }
                let byte = UInt64(buffer[pos])
                pos += 1
                result |= (byte & 0x7F) << shift
                if byte & 0x80 == 0 { return result }
                shift += 7
            }
        }

        while pos < count {
            guard let tag = readVarint() else { return nil }
            let fieldNumber = tag >> 3
            let wireType = tag & 0x07
            if fieldNumber == 0 { return nil }
            switch wireType {
            case 0:
                guard readVarint() != nil else { return nil }
            case 1:
                guard 8 <= count - pos else { return nil }
                pos += 8
            case 2:
                guard let lenVal = readVarint(), lenVal <= UInt64(Int.max), Int(lenVal) <= count - pos else { return nil }
                let len = Int(lenVal)
                if fieldNumber == 1 {
                    return String(bytes: Array(buffer[pos ..< pos + len]), encoding: .utf8)
                }
                pos += len
            case 5:
                guard 4 <= count - pos else { return nil }
                pos += 4
            default:
                return nil
            }
        }
        return nil
    }

    @objc func initialize(_ call: CAPPluginCall) {
        CapacitorPluginPlugin.sharedInstance = self
        let relativePath = call.getString("path") ?? "scxml/Root.scxml"

        let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!

        guard let zipURL = Bundle.main.url(forResource: "cell_assets", withExtension: "zip", subdirectory: "public") else {
            return call.reject("Failed to find public/cell_assets.zip in App Bundle")
        }

        // Mirror Android extractAssets: OTA-managed assets win over the embedded bundle.
        // - bin/cell_apk_version tracks the last extracted bundle version (CFBundleVersion).
        // - cell_assets_etag.json under bin/ means OTA has taken over (written by OtaAssets.scxml).
        // Skip embedded extraction when OTA assets are present, unless the App itself was upgraded.
        let binDir = docsDir.appendingPathComponent("bin")
        let versionFile = binDir.appendingPathComponent("cell_apk_version")
        let etagFile = binDir.appendingPathComponent("cell_assets_etag.json")
        let currentVersion = Int64(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
        let storedText = (try? String(contentsOf: versionFile, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let storedVersion = Int64(storedText) ?? 0
        if storedVersion > 0 && currentVersion > storedVersion {
            print("[CapacitorPlugin] App upgraded: version \(storedVersion) -> \(currentVersion), invalidating OTA etag")
            try? FileManager.default.removeItem(at: etagFile)
        }

        // Seed-wins rule: a bigger seed BUILD_NUMBER forces re-extraction even
        // when the OTA etag file exists (covers cover-install with new seed).
        var seedBuild = -1
        var localBuild = -1
        if let archive = Archive(url: zipURL, accessMode: .read) {
            seedBuild = Self.seedBuildNumber(archive: archive)
            localBuild = Self.sandboxBuildNumber(docsDir: docsDir)
            print("[CapacitorPlugin] seed BUILD_NUMBER=\(seedBuild) sandbox BUILD_NUMBER=\(localBuild)")
            if seedBuild > localBuild {
                print("[CapacitorPlugin] Seed is newer, invalidating OTA etag and re-extracting")
                try? FileManager.default.removeItem(at: etagFile)
            }
        }

        let otaApplied = FileManager.default.fileExists(atPath: etagFile.path)
        let alreadyExtracted = (storedVersion > 0 && currentVersion == storedVersion && localBuild >= 0 && seedBuild <= localBuild)

        if otaApplied {
            print("[CapacitorPlugin] Skip embedded asset extraction: OTA-managed assets present")
        } else if alreadyExtracted {
            print("[CapacitorPlugin] Skip embedded asset extraction: sandbox assets already match version \(currentVersion)")
        } else {
            // Pre-unzip cleanup to prevent "file already exists" conflicts.
            // CRITICAL: NEVER delete user data directory (data/) or any existing directory!
            do {
                if let archive = Archive(url: zipURL, accessMode: .read) {
                    for entry in archive {
                        // Skip any directory entries and protect persistent user data (data/)
                        if entry.path.hasPrefix("data") || entry.type == .directory || entry.path.hasSuffix("/") {
                            continue
                        }
                        let targetURL = docsDir.appendingPathComponent(entry.path)
                        var isDir: ObjCBool = false
                        if FileManager.default.fileExists(atPath: targetURL.path, isDirectory: &isDir) {
                            if !isDir.boolValue {
                                try FileManager.default.removeItem(at: targetURL)
                            }
                        }
                    }
                }
            } catch {
                print("[CapacitorPlugin] Warning during pre-unzip cleanup: \(error.localizedDescription)")
            }

            do {
                try FileManager.default.unzipItem(at: zipURL, to: docsDir)
                print("[CapacitorPlugin] Successfully unzipped cell_assets.zip to \(docsDir.path)")
            } catch {
                return call.reject("Failed to unzip cell_assets.zip to Documents directory: \(error.localizedDescription)")
            }

            try? FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
            try? String(currentVersion).write(to: versionFile, atomically: true, encoding: .utf8)
        }

        let fullPath = docsDir.appendingPathComponent(relativePath).path

        // Mirror Android JniBridge (chdir to <root>/bin) so the iOS environment
        // behaves exactly like the PC/Android profile. Create bin/ and data/ if missing.
        try? FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        let dataDir = docsDir.appendingPathComponent("data")
        try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        FileManager.default.changeCurrentDirectoryPath(binDir.path)
        let chdirRes = Darwin.chdir(binDir.path)
        print("[CapacitorPlugin] Changed POSIX CWD to: \(binDir.path), result: \(chdirRes)")

        // C-interop trampoline: C callback → Swift notifyListeners
        let result = iOSPlugin_CreateInstance(
            { _, _, name, payload, size in
                guard let plugin = CapacitorPluginPlugin.sharedInstance,
                      let name = name else { return }
                let nameStr = String(cString: name)
                // Intercept native key requests: reply directly without touching WebView listeners.
                // This async block must not capture self or outer locals (C callback safety).
                // Native Pathway events arrive wrapped in a Web.WebEvent envelope;
                // unwrap synchronously here so the async reply captures nothing.
                let isRequestDbKey = (nameStr == "Storage.RequestDbKey")
                    || (nameStr == "Web.WebEvent"
                        && CapacitorPluginPlugin.extractWebEventName(payload, size: size) == "Storage.RequestDbKey")
                if isRequestDbKey {
                    DispatchQueue.global(qos: .userInitiated).async {
                        if let dbKey = CapacitorPluginPlugin.getOrCreateDbKeyHex() {
                            let payload = CapacitorPluginPlugin.buildSetDbKeyPayload(dbKey)
                            payload.withUnsafeBytes { ptr in
                                iOSPlugin_SendEvent(
                                    "Storage.SetDbKey",
                                    ptr.baseAddress,
                                    Int32(payload.count)
                                )
                            }
                            print("[CapacitorPlugin] Handled Storage.RequestDbKey -> sent Storage.SetDbKey")
                        } else {
                            print("[CapacitorPlugin] Handled Storage.RequestDbKey -> failed to obtain device DB key")
                        }
                    }
                    return
                }
                // Encode payload as Base64 string (matches Android behaviour)
                var base64Payload = ""
                if let payload = payload, size > 0 {
                    let data = Data(bytes: payload, count: Int(size))
                    base64Payload = data.base64EncodedString()
                }
                
                // CRITICAL: WebKit JS evaluation MUST happen on the Main Thread
                DispatchQueue.main.async {
                    plugin.notifyListeners("packetIn", data: [
                        "name": nameStr,
                        "payload": base64Payload
                    ])
                }
            },
            nil,
            "kernelCallback",
            fullPath
        )

        if result == 0 {
            // No early blind Storage.SetDbKey push: on a fresh install the kernel
            // Pathway may not exist yet and the event would be dropped. The key
            // is pulled on demand once SetupDB is ready (Storage.RequestDbKey).
            call.resolve()
        } else {
            call.reject("Failed to initialize Cell instance, code: \(result)")
        }
    }

    @objc func destroy(_ call: CAPPluginCall) {
        iOSPlugin_Destroy()
        CapacitorPluginPlugin.sharedInstance = nil
        call.resolve()
    }

    @objc func packetOut(_ call: CAPPluginCall) {
        guard let name = call.getString("name") else {
            return call.reject("name required")
        }
        // Decode Base64 payload (matches Android behaviour)
        let base64Payload = call.getString("payload") ?? ""
        let payloadBytes = Data(base64Encoded: base64Payload) ?? Data()
        payloadBytes.withUnsafeBytes { ptr in
            iOSPlugin_SendEvent(
                name,
                ptr.baseAddress,
                Int32(payloadBytes.count)
            )
        }
        call.resolve()
    }

    // MARK: - Foreground Service (Android-only, no-op on iOS)
    // Phase 1 iOS runs order-taking in the foreground only (no P2PService
    // counterpart). Resolve immediately so shared JS code paths stay intact.
    @objc func startForegroundService(_ call: CAPPluginCall) {
        print("[CapacitorPlugin] startForegroundService: no-op on iOS")
        call.resolve()
    }

    @objc func stopForegroundService(_ call: CAPPluginCall) {
        print("[CapacitorPlugin] stopForegroundService: no-op on iOS")
        call.resolve()
    }

    // MARK: - Mic Permission (resolves after the user answers the dialog)
    @objc func requestMicPermission(_ call: CAPPluginCall) {
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
                call.resolve(["granted": granted])
            }
        }
    }

    // MARK: - Audio Recording (Voiceprint)

    private var recordingEngine: AVAudioEngine?
    private var recordedSamples: [Float] = []
    private var isRecording = false
    private let sampleLock = NSLock()

    @objc func startRecording(_ call: CAPPluginCall) {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .spokenAudio, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            // Fallback to default mode if .spokenAudio is unsupported
            do {
                try audioSession.setCategory(.record, mode: .default, options: .duckOthers)
                try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            } catch {
                return call.reject("Failed to set up audio session: \(error.localizedDescription)")
            }
        }

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        guard recordingFormat.sampleRate > 0 else {
            return call.reject("Invalid microphone input sample rate")
        }

        // Resample to 16kHz mono float for Whisper STT & voiceprint extraction.
        guard let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false) else {
            return call.reject("Failed to create target audio format")
        }

        guard let converter = AVAudioConverter(from: recordingFormat, to: targetFormat) else {
            return call.reject("Failed to create audio converter from \(recordingFormat) to \(targetFormat)")
        }

        sampleLock.lock()
        recordedSamples = []
        isRecording = true
        sampleLock.unlock()

        let sampleRateRatio = 16000.0 / recordingFormat.sampleRate

        inputNode.installTap(onBus: 0, bufferSize: 4096, format: recordingFormat) { [weak self] buffer, _ in
            guard let self = self, self.isRecording else { return }

            let targetFrameCapacity = AVAudioFrameCount(Double(buffer.frameLength) * sampleRateRatio) + 256
            guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: targetFrameCapacity) else { return }

            var isDataProvided = false
            var error: NSError?
            let status = converter.convert(to: outputBuffer, error: &error) { _, outStatus in
                if isDataProvided {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                isDataProvided = true
                outStatus.pointee = .haveData
                return buffer
            }

            if (status == .haveData || status == .inputRanDry), outputBuffer.frameLength > 0 {
                if let channelData = outputBuffer.floatChannelData?[0] {
                    let count = Int(outputBuffer.frameLength)
                    self.sampleLock.lock()
                    self.recordedSamples.append(contentsOf: UnsafeBufferPointer(start: channelData, count: count))
                    self.sampleLock.unlock()
                }
            }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            return call.reject("Failed to start audio engine: \(error.localizedDescription)")
        }

        recordingEngine = engine
        print("[CapacitorPlugin] iOS startRecording: engine started, target 16kHz float")
        call.resolve()
    }

    @objc func stopRecording(_ call: CAPPluginCall) {
        isRecording = false
        recordingEngine?.stop()
        recordingEngine?.inputNode.removeTap(onBus: 0)
        recordingEngine = nil

        sampleLock.lock()
        let samples = recordedSamples
        recordedSamples = []
        sampleLock.unlock()

        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)

        let ret: [String: Any] = ["audioData": samples]
        print("[CapacitorPlugin] iOS stopRecording: \(samples.count) samples")
        call.resolve(ret)
    }

    // MARK: - Speech Recognition (STT)

    @objc func speechRecognize(_ call: CAPPluginCall) {
        let lang = call.getString("lang") ?? "zh-TW"
        let durationMs = call.getInt("speakDurationMs") ?? call.getInt("durationMs") ?? 4000

        SFSpeechRecognizer.requestAuthorization { status in
            guard status == .authorized else {
                call.reject("Speech recognition not authorized, status: \(status.rawValue)")
                return
            }

            let locale = Locale(identifier: lang)
            guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
                call.reject("Speech recognizer not available for locale: \(lang)")
                return
            }

            // Use Audio Session for mic input
            let audioSession = AVAudioSession.sharedInstance()
            do {
                try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
                try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            } catch {
                call.reject("Failed to set up audio session: \(error.localizedDescription)")
                return
            }

            let audioEngine = AVAudioEngine()
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = false

            let inputNode = audioEngine.inputNode
            let recordingFormat = inputNode.outputFormat(forBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
                request.append(buffer)
            }

            audioEngine.prepare()
            do {
                try audioEngine.start()
            } catch {
                call.reject("Failed to start audio engine: \(error.localizedDescription)")
                return
            }

            var resolved = false
            let semaphore = DispatchSemaphore(value: 0)

            let recognitionTask = recognizer.recognitionTask(with: request) { result, error in
                guard !resolved else { return }

                if let result = result {
                    resolved = true
                    let text = result.bestTranscription.formattedString
                    let ret: [String: Any] = ["text": text]
                    call.resolve(ret)
                    audioEngine.stop()
                    inputNode.removeTap(onBus: 0)
                    try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
                    semaphore.signal()
                } else if error != nil {
                    resolved = true
                    let ret: [String: Any] = ["text": ""]
                    call.resolve(ret)
                    audioEngine.stop()
                    inputNode.removeTap(onBus: 0)
                    try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
                    semaphore.signal()
                }
            }

            // Safety timeout
            DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(durationMs)) {
                if !resolved {
                    resolved = true
                    recognitionTask.cancel()
                    audioEngine.stop()
                    inputNode.removeTap(onBus: 0)
                    try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
                    let ret: [String: Any] = ["text": ""]
                    call.resolve(ret)
                    semaphore.signal()
                }
            }

            semaphore.wait()
        }
    }
}
