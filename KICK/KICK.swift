import SwiftUI
import AVFoundation
import ReplayKit
import Photos
import Speech
import Vision
import CoreImage
import UIKit

@main struct KickSimulatorApp: App { var body: some Scene { WindowGroup { ContentView() } } }

final class Camera: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
 @Published var scene = ""
 @Published var cameraError = ""
 private let output = AVCaptureVideoDataOutput()
 private let frames = DispatchQueue(label: "camera.frames")
 private var lastFrame = Date.distantPast
 func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
 guard Date().timeIntervalSince(lastFrame) > 4, let pixel = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }; lastFrame = Date()
 let request = VNClassifyImageRequest()
 try? VNImageRequestHandler(cvPixelBuffer: pixel, options: [:]).perform([request])
 let labels = (request.results ?? []).filter { $0.confidence > 0.35 }.prefix(3).map { $0.identifier }
 DispatchQueue.main.async { self.scene = labels.joined(separator: ", ") }
 }
 let session = AVCaptureSession()
 private let queue = DispatchQueue(label: "camera")
 private var front = true
 func start() { AVCaptureDevice.requestAccess(for: .video) { ok in if ok { self.queue.async { self.configure(); if !self.session.isRunning { self.session.startRunning() } } } else { DispatchQueue.main.async { self.cameraError = "Camera access denied. Enable it in iPhone Settings." } } } }
 func flip() { queue.async { self.front.toggle(); self.configure() } }
 private func configure() {
 session.beginConfiguration(); defer { session.commitConfiguration() }
 session.sessionPreset = .high
 guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: front ? .front : .back), let input = try? AVCaptureDeviceInput(device: device) else { return }
 for old in session.inputs { session.removeInput(old) }
 if session.canAddInput(input) { session.addInput(input) }
 if !session.outputs.contains(output), session.canAddOutput(output) { output.alwaysDiscardsLateVideoFrames = true; output.setSampleBufferDelegate(self, queue: frames); session.addOutput(output) }
 }
}
struct Preview: UIViewRepresentable {
 let session: AVCaptureSession
 final class Surface: UIView {
 override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
 var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
 override func layoutSubviews() { super.layoutSubviews(); orient() }
 override func didMoveToWindow() { super.didMoveToWindow(); orient() }
 func orient() {
 guard let orientation = window?.windowScene?.interfaceOrientation, let connection = preview.connection, connection.isVideoOrientationSupported else { return }
 switch orientation {
 case .landscapeLeft: connection.videoOrientation = .landscapeLeft
 case .landscapeRight: connection.videoOrientation = .landscapeRight
 case .portraitUpsideDown: connection.videoOrientation = .portraitUpsideDown
 default: connection.videoOrientation = .portrait
 }
 }
 }
 func makeUIView(context: Context) -> Surface { let v = Surface(); v.preview.session = session; v.preview.videoGravity = .resizeAspectFill; return v }
 func updateUIView(_ uiView: Surface, context: Context) { uiView.orient() }
}
struct Comment: Identifiable { let id = UUID(); let name: String; let message: String; var role: String = ""; var gift: Bool = false }
struct RecordingPreview: UIViewControllerRepresentable {
 let controller: RPPreviewViewController
 let done: () -> Void
 final class Coordinator: NSObject, RPPreviewViewControllerDelegate { let done: () -> Void; init(_ done: @escaping () -> Void) { self.done = done }; func previewControllerDidFinish(_ previewController: RPPreviewViewController) { done() } }
 func makeCoordinator() -> Coordinator { Coordinator(done) }
 func makeUIViewController(context: Context) -> RPPreviewViewController { controller.previewControllerDelegate = context.coordinator; return controller }
 func updateUIViewController(_ uiViewController: RPPreviewViewController, context: Context) {}
}
struct ContentView: View {
 @StateObject private var camera = Camera()
 @State private var comments: [Comment] = []
 @State private var viewers = 25.0
 @State private var target = 2200.0
 @State private var growth = 12.0
 @State private var fluctuation = 8.0
 @State private var autoGrowth = true
 @State private var chatEnabled = true
 @State private var personality = "Mixed"
 @State private var memory = false
 @State private var customName = ""
 @State private var customMessage = ""
 @AppStorage("customPhrases") private var phraseBank = ""
 @AppStorage("phraseChance") private var phraseChance = 25.0
 @AppStorage("phraseMode") private var phraseMode = "Exact"
 @AppStorage("phraseTrigger") private var phraseTrigger = ""
 @AppStorage("recognizedNames") private var recognizedNames = ""
 private var phrases: [String] { phraseBank.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } }

 @State private var microphone = true
 @AppStorage("chatInterval") private var interval = 2.4
 @AppStorage("responseLength") private var responseLength = "Short"
 @AppStorage("memoryDepth") private var memoryDepth = 6.0
 @AppStorage("emojiStyle") private var emojiStyle = "Occasional"
 @AppStorage("avoidRepeats") private var avoidRepeats = true
 private var wordLimit: Int { responseLength == "Very short" ? 4 : responseLength == "Short" ? 10 : responseLength == "Medium" ? 20 : 35 }
 private func shaped(_ message: String) -> String { String(message.split(whereSeparator: { $0.isWhitespace }).prefix(wordLimit).joined(separator: " ").prefix(180)) }
 @State private var last = Date.distantPast
 @StateObject private var capture = ClipCapture()
 @State private var voiceClip = true
 @State private var clipSeconds = 120.0
 @State private var recording = false
 @State private var busy = false
 @State private var active = false
 @State private var showSetup = true
 @State private var settings = false
 @State private var topic = "Just chatting"
 @AppStorage("aiEndpoint") private var endpoint = ""
 @AppStorage("aiToken") private var token = ""
 @State private var contextual = false
 @State private var speechContext = ""
 @State private var previousScene = ""
 @State private var error = ""
 @State private var preview: RPPreviewViewController?
 @State private var showPreview = false
 @State private var started = Date()
 @State private var pending = false
 @State private var gifts = true
 @State private var giftChance = 4.0
 @State private var moderators = true
 @State private var subscribers = true
 @State private var giftedTotal = 0
 private let green = Color(red: 0.33, green: 0.99, blue: 0.08)
 private let timer = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()
 private let names = ["pixeljay", "nightowl", "masonlive", "lunarwave", "chattyalex", "nova77", "itsriver", "echozone"]
 var body: some View {
 GeometryReader { geometry in
 let wide = geometry.size.width > geometry.size.height
 ZStack {
 Color.black.ignoresSafeArea()
 Preview(session: camera.session).ignoresSafeArea()
 LinearGradient(colors: [.black.opacity(0.65), .clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
 VStack(alignment: .leading, spacing: 12) {
 HStack { Text("KICK").font(.system(size: 30, weight: .black, design: .monospaced)).foregroundStyle(green); Spacer(); Text("Practice").font(.caption2); Image(systemName: "eye"); Text("\(Int(viewers))"); Text(active ? "● LIVE" : "READY").font(.caption.bold()).padding(7).background(active ? Color.red : Color.black.opacity(0.8)).clipShape(RoundedRectangle(cornerRadius: 5)); if !recording && !busy { Button { settings = true } label: { Image(systemName: "gearshape.fill").font(.title2) } } }.font(.caption.bold())
 Spacer()
 if !camera.cameraError.isEmpty { Text(camera.cameraError).font(.caption).padding(6).background(.black) }
 ForEach(comments.suffix(wide ? 3 : 6)) { c in HStack(alignment: .top, spacing: 7) { if c.gift { Image(systemName: "gift.fill").foregroundStyle(green) }; if !c.role.isEmpty { Image(systemName: c.role == "MOD" ? "shield.fill" : "star.fill").foregroundStyle(c.role == "MOD" ? green : .yellow); Text(c.role).font(.caption2.bold()) }; Text(c.name).foregroundStyle(green).bold(); Text(c.message).foregroundStyle(c.gift ? green : .white) }.font(.system(size: wide ? 10 : 13)).lineLimit(wide ? 2 : 3).frame(maxWidth: wide ? geometry.size.width * 0.52 : geometry.size.width, alignment: .leading).padding(5).background(.black.opacity(0.55)).clipShape(RoundedRectangle(cornerRadius: 5)) }
 HStack { Spacer();  if !busy { Button { camera.flip() } label: { Image(systemName: "camera.rotate").font(.title2) }; Button { toggle() } label: { Label(recording ? "Stop & save" : "Start", systemImage: recording ? "stop.circle.fill" : "record.circle").font(.headline).padding(12).background(recording ? Color.red : green).foregroundStyle(.black).clipShape(Capsule()) }.disabled(busy); Button { active.toggle(); if active { last = .distantPast } } label: { Image(systemName: active ? "pause.fill" : "play.fill").font(.title2) }.disabled(recording || busy) } }
 }.padding(wide ? 8 : 16).foregroundStyle(.white)
 }
 }.contentShape(Rectangle()).onLongPressGesture(minimumDuration: 1.2) { if recording && !busy { toggle() } }.preferredColorScheme(.dark).onAppear { camera.start() }.onReceive(timer) { now in if active && now.timeIntervalSince(last) >= interval { last = now; if autoGrowth { let drift = min(growth, max(-growth, (target - viewers) * 0.08)); viewers = max(0, min(100000, viewers + drift + Double.random(in: -fluctuation...fluctuation))) }; if chatEnabled { generate() }; if gifts && Double.random(in: 0..<100) < giftChance { let count = [1,1,1,5,5,10].randomElement()!; giftedTotal += count; comments.append(Comment(name: names.randomElement()!, message: "gifted \(count) simulated sub\(count == 1 ? "" : "s")!", gift: true)); if comments.count > 60 { comments.removeFirst() } } } }
 .alert("Private practice session", isPresented: $showSetup) { Button("Continue", role: .cancel) {} } message: { Text("The audience, chat and engagement are generated. No public broadcast takes place. Recordings include a disclosure.") }
 .sheet(isPresented: $settings) { NavigationStack { Form { Section("Simulated audience") {
 Toggle("Automatic audience growth", isOn: $autoGrowth)
 Text("Current viewers: \(Int(viewers))"); Slider(value: $viewers, in: 0...100000, step: 1)
 TextField("Current viewer count", value: $viewers, format: .number).keyboardType(.numberPad)
 Text("Target viewers: \(Int(target))"); TextField("Target", value: $target, format: .number).keyboardType(.numberPad)
 Text("Growth per update: \(Int(growth))"); Slider(value: $growth, in: 0...100, step: 1)
 Text("Random variation: \(Int(fluctuation))"); Slider(value: $fluctuation, in: 0...100, step: 1)
 Button("Reset audience to 25") { viewers = 25 }
 }; Section("Chat and reactions") {
 Toggle("Automatic comments", isOn: $chatEnabled)
 Text("Comments per minute: \(Int(60 / interval))"); Slider(value: $interval, in: 0.6...60, step: 0.2)
 Picker("Personality", selection: $personality) { ForEach(["Mixed", "Supportive", "Funny", "Curious"], id: \.self) { Text($0) } }
 TextField("Conversation topic", text: $topic)
 Picker("Response length", selection: $responseLength) { ForEach(["Very short", "Short", "Medium", "Long"], id: \.self) { Text($0) } }
 Picker("Emoji frequency", selection: $emojiStyle) { ForEach(["None", "Occasional", "Frequent"], id: \.self) { Text($0) } }
 Toggle("Avoid repeated comments", isOn: $avoidRepeats)
 Toggle("Remember recent chat", isOn: $memory)
 if memory { Text("Recent messages: \(Int(memoryDepth))"); Slider(value: $memoryDepth, in: 2...20, step: 1) }
 Toggle("Moderator badges", isOn: $moderators)
 Toggle("Subscriber badges", isOn: $subscribers)
 Toggle("Simulated gifted subscriptions", isOn: $gifts)
 Text("Gift chance per update: \(Int(giftChance))%")
 Slider(value: $giftChance, in: 0...30, step: 1)
 Text("Simulated gifts: \(giftedTotal)")
 Button("Reset gifts") { giftedTotal = 0 }
 Button("Clear chat") { comments.removeAll() }
 TextField("Fictional username", text: $customName)
 TextField("Custom comment", text: $customMessage)
 Button("Insert comment") { comments.append(Comment(name: customName.isEmpty ? "simviewer" : String(customName.prefix(32)), message: String(customMessage.prefix(180)))); customMessage = "" }.disabled(customMessage.isEmpty)
 }; Section("Custom phrases") {
 Text("One phrase per line. Edit or delete lines to change your saved phrases.")
 TextEditor(text: $phraseBank).frame(minHeight: 100)
 Picker("Phrase mode", selection: $phraseMode) { ForEach(["Exact", "Natural variations", "Context-triggered"], id: \.self) { Text($0) } }
 Text("Phrase chance: \(Int(phraseChance))%")
 Slider(value: $phraseChance, in: 0...100, step: 5)
 TextField("Trigger word or phrase", text: $phraseTrigger)
 TextField("Recognized names (comma separated)", text: $recognizedNames)
 Text("Triggers match recent speech or scene labels. Natural variations use the optional server; otherwise exact phrases are used. Names are context hints, not face identification.")
 }; Section("Recording") { Toggle("Record microphone audio", isOn: $microphone).disabled(recording); Toggle("Voice command: Clip it", isOn: $voiceClip); Text("Clip length: \(Int(clipSeconds)) seconds"); Slider(value: $clipSeconds, in: 30...180, step: 15); Text("Press and hold the stream for 1.2 seconds to stop. Full recording and clips save to Photos. Settings remain hidden during capture.") }; Section("Optional AI server") { Toggle("Use scene labels and speech for AI chat", isOn: $contextual); SecureField("Server access token", text: $token); Text("When enabled, scene labels and recent speech are sent to your configured server during sessions. Raw camera frames are not uploaded."); TextField("HTTPS endpoint", text: $endpoint).textInputAutocapitalization(.never).keyboardType(.URL); Text("Without a server, comments are generated from local templates.") } }.navigationTitle("Settings").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { settings = false } } } } }
 .sheet(isPresented: $showPreview) { if let preview { RecordingPreview(controller: preview) { showPreview = false; self.preview = nil }.ignoresSafeArea() } }
 .alert("KICK", isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })) { Button("OK") { error = "" } } message: { Text(error) }
 }
 private func append(_ message: String) { let name = names.randomElement()!; let role = moderators && ["pixeljay", "nightowl"].contains(name) ? "MOD" : subscribers && ["masonlive", "lunarwave", "nova77"].contains(name) ? "SUB" : ""; comments.append(Comment(name: name, message: message, role: role)); if comments.count > 60 { comments.removeFirst() } }
 private func generate() {
 let mixed = ["Hey chat!", "How's everyone doing?", "Tell us more about \(topic)!", "Just joined 👋", "That's interesting", "What do you think about \(topic)?", "W stream", "Anyone else watching?"]
 let scene = contextual ? camera.scene : ""
 let changed = !scene.isEmpty && scene != previousScene
 previousScene = scene
 let fallback = changed ? ["Is that \(scene.components(separatedBy: ",").first ?? "something new")?", "What are you showing us?"] : personality == "Supportive" ? ["Keep it up!", "Great stream!"] : personality == "Funny" ? ["Chat is wild today 😂", "That deserves a clip"] : personality == "Curious" ? ["What got you into \(topic)?", "Can you explain more?"] : mixed
 guard !pending else { return }
 let trigger = phraseTrigger.trimmingCharacters(in: .whitespacesAndNewlines)
 let eligible = phraseMode != "Context-triggered" || (!trigger.isEmpty && (scene + " " + (contextual ? speechContext : "")).localizedCaseInsensitiveContains(trigger))
 let selectedPhrase = eligible && Double.random(in: 0..<100) < phraseChance ? phrases.randomElement() : nil
 if let phrase = selectedPhrase, phraseMode != "Natural variations" { append(String(phrase.prefix(180))); return }

 guard let url = URL(string: endpoint), url.scheme == "https" else { append(shaped(selectedPhrase ?? fallback.randomElement()!)); return }
 pending = true
 Task { @MainActor in
 defer { pending = false }
 var request = URLRequest(url: url); request.httpMethod = "POST"; request.timeoutInterval = 10; request.setValue("application/json", forHTTPHeaderField: "Content-Type")
 request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
 request.httpBody = try? JSONSerialization.data(withJSONObject: ["topic": topic, "recent": memory ? comments.suffix(Int(memoryDepth)).map { $0.message } : [], "personality": personality, "scene": scene, "speech": contextual ? speechContext : "", "phrase": selectedPhrase ?? "", "names": recognizedNames, "response_length": responseLength, "emoji_style": emojiStyle, "avoid_repeats": avoidRepeats])
 do { let (data, response) = try await URLSession.shared.data(for: request); guard (response as? HTTPURLResponse)?.statusCode == 200, let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any], let message = obj["comment"] as? String else { throw URLError(.badServerResponse) }; if active { let text = shaped(message); if !avoidRepeats || !comments.suffix(6).contains(where: { $0.message == text }) { append(text) } } } catch { if active { append(shaped(selectedPhrase ?? fallback.randomElement()!)) } }
 }
 }
 private func toggle() {
 busy = true
 if recording { capture.stop { result in busy = false; recording = false; active = false; if let result { error = result } } }
 else { settings = false; capture.clipCommands = voiceClip; speechContext = ""; capture.transcript = { speechContext = $0 }; capture.start(microphone: microphone, voice: voiceClip || contextual, seconds: clipSeconds, report: { error = $0 }) { failure in busy = false; if let failure { error = failure } else { recording = true; active = true; started = Date(); last = .distantPast } } }
 }
}

// Screen capture is split into short files; the full session and highlights
// are assembled independently so exporting a clip does not stop capture.
final class ClipCapture: ObservableObject {
 var clipCommands = true
 var transcript: (String) -> Void = { _ in }
 private let q = DispatchQueue(label: "sim.capture")
 private var writer: AVAssetWriter?
 private var video: AVAssetWriterInput?
 private var audio: AVAssetWriterInput?
 private var origin = CMTime.invalid
 private var lastVideo = CMTime.invalid
 private var frameWidth = 0
 private var frameHeight = 0
 private var files: [(URL, Double)] = []
 private var closing = DispatchGroup()
 private var speech: SFSpeechAudioBufferRecognitionRequest?
 private var task: SFSpeechRecognitionTask?
 private var recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
 private var clipLength = 120.0
 private var lastCommand = Date.distantPast
 private var seen = 0
 private var running = false
 private var report: (String) -> Void = { _ in }
 private func notify(_ message: String) { DispatchQueue.main.async { self.report(message) } }
 func start(microphone: Bool, voice: Bool, seconds: Double, report: @escaping (String)->Void, done: @escaping (String?)->Void) {
 self.report = report
 let r = RPScreenRecorder.shared()
 guard r.isAvailable else { done("Recording unavailable"); return }
 q.sync { files = []; clipLength = seconds; running = true; lastCommand = .distantPast }
 r.isMicrophoneEnabled = microphone
 if voice && microphone { SFSpeechRecognizer.requestAuthorization { status in self.q.async { if status == .authorized && self.running { self.beginSpeech() } } } }
 r.startCapture(handler: { buffer, type, err in
 self.q.async { if let err { self.notify(err.localizedDescription); return }; guard self.running else { return }; self.consume(buffer, type) }
 }, completionHandler: { err in DispatchQueue.main.async { if err != nil { self.q.async { self.running = false; self.task?.cancel(); self.task = nil; self.speech = nil } }; done(err?.localizedDescription) } })
 }
 private func beginSpeech() {
 guard running, let recognizer, recognizer.isAvailable else { return }
 let request = SFSpeechAudioBufferRecognitionRequest(); request.shouldReportPartialResults = true
 if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
 speech = request; seen = 0
 task = recognizer.recognitionTask(with: request) { result, err in self.q.async {
 guard self.running, self.speech === request else { return }
 if let result {
 let spoken = String(result.bestTranscription.formattedString.suffix(500)); DispatchQueue.main.async { self.transcript(spoken) }
 let words = result.bestTranscription.formattedString.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
 let count = zip(words, words.dropFirst()).filter { $0.0 == "clip" && $0.1 == "it" }.count
 if self.clipCommands && count > self.seen && Date().timeIntervalSince(self.lastCommand) > 3 { self.lastCommand = Date(); self.highlight() }
 self.seen = max(self.seen, count)
 }
 if err != nil || result?.isFinal == true { self.speech = nil; self.task = nil; self.q.asyncAfter(deadline: .now() + 1) { if self.running && self.speech == nil { self.beginSpeech() } } }
 } }
 }
 private func consume(_ b: CMSampleBuffer, _ type: RPSampleBufferType) {
 guard CMSampleBufferDataIsReady(b) else { return }
 if type == .audioMic { speech?.appendAudioSampleBuffer(b) }
 let t = CMSampleBufferGetPresentationTimeStamp(b)
 if type == .video {
 guard let pixel = CMSampleBufferGetImageBuffer(b) else { return }
 if writer != nil && (CMTimeGetSeconds(t - origin) >= 15 || frameWidth != CVPixelBufferGetWidth(pixel) || frameHeight != CVPixelBufferGetHeight(pixel)) { closeSegment() }
 if writer == nil { openSegment(b, t) }
 if let video, video.isReadyForMoreMediaData, video.append(b) { lastVideo = t }
 } else if type == .audioMic, let audio, origin.isValid, t >= origin, audio.isReadyForMoreMediaData { _ = audio.append(b) }
 }
 private func openSegment(_ b: CMSampleBuffer, _ t: CMTime) {
 guard let pixel = CMSampleBufferGetImageBuffer(b) else { return }
 let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
 do {
 let w = try AVAssetWriter(outputURL: url, fileType: .mp4)
 let v = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: CVPixelBufferGetWidth(pixel), AVVideoHeightKey: CVPixelBufferGetHeight(pixel)])
 let a = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96000])
 v.expectsMediaDataInRealTime = true; a.expectsMediaDataInRealTime = true
 guard w.canAdd(v), w.canAdd(a) else { return }; w.add(v); w.add(a)
 guard w.startWriting() else { return }; w.startSession(atSourceTime: t)
 frameWidth = CVPixelBufferGetWidth(pixel); frameHeight = CVPixelBufferGetHeight(pixel)
 writer = w; video = v; audio = a; origin = t; lastVideo = t
 } catch { notify(error.localizedDescription) }
 }
 private func closeSegment() {
 guard let w = writer else { return }
 let duration = max(0, CMTimeGetSeconds(lastVideo - origin) + 1.0/30)
 video?.markAsFinished(); audio?.markAsFinished(); writer = nil; video = nil; audio = nil; origin = .invalid
 files.append((w.outputURL, duration)); closing.enter()
 w.finishWriting { if w.status != .completed { self.notify(w.error?.localizedDescription ?? "Segment failed") }; self.closing.leave() }
 }
 private func highlight() {
 closeSegment(); let snapshot = files; let seconds = clipLength
 closing.notify(queue: q) { self.export(snapshot, last: seconds) { error in if let error { self.notify(error) } } }
 }
 func stop(done: @escaping (String?)->Void) {
 RPScreenRecorder.shared().stopCapture { err in self.q.async {
 self.running = false; self.speech?.endAudio(); self.task?.cancel(); self.task = nil; self.speech = nil
 self.closeSegment(); let snapshot = self.files
 self.closing.notify(queue: self.q) { self.export(snapshot, last: nil) { failure in DispatchQueue.main.async { done(failure ?? err?.localizedDescription) } } }
 } }
 }
 private func export(_ parts: [(URL, Double)], last: Double?, done: @escaping (String?)->Void) {
 Task {
 do {
 let composition = AVMutableComposition()
 guard let v = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid), let a = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw NSError(domain: "Capture", code: 1) }
 var cursor = CMTime.zero
 var instructions: [AVMutableVideoCompositionInstruction] = []
 var canvas = CGSize.zero
 for (url, _) in parts {
 let asset = AVURLAsset(url: url)
 let duration = try await asset.load(.duration)
 guard let source = try await asset.loadTracks(withMediaType: .video).first else { continue }
 let range = try await source.load(.timeRange)
 let length = CMTimeMinimum(duration, range.duration)
 try v.insertTimeRange(CMTimeRange(start: range.start, duration: length), of: source, at: cursor)
 let size = try await source.load(.naturalSize)
 let transform = try await source.load(.preferredTransform)
 let bounds = CGRect(origin: .zero, size: size).applying(transform).standardized
 if canvas == .zero { canvas = CGSize(width: abs(bounds.width), height: abs(bounds.height)) }
 let scale = min(canvas.width / max(1, bounds.width), canvas.height / max(1, bounds.height))
 let fitted = transform.concatenating(CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY)).concatenating(CGAffineTransform(scaleX: scale, y: scale)).concatenating(CGAffineTransform(translationX: (canvas.width - bounds.width * scale) / 2, y: (canvas.height - bounds.height * scale) / 2))
 let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: v); layer.setTransform(fitted, at: cursor)
 let instruction = AVMutableVideoCompositionInstruction(); instruction.timeRange = CMTimeRange(start: cursor, duration: length); instruction.layerInstructions = [layer]; instructions.append(instruction)
 if let sound = try await asset.loadTracks(withMediaType: .audio).first { let ar = try await sound.load(.timeRange); let len = CMTimeMinimum(length, ar.duration); if len > .zero { try a.insertTimeRange(CMTimeRange(start: ar.start, duration: len), of: sound, at: cursor) } }
 cursor = cursor + length
 }
 guard cursor > .zero, let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else { throw NSError(domain: "No footage available", code: 2) }
 let layout = AVMutableVideoComposition(); layout.renderSize = canvas; layout.frameDuration = CMTime(value: 1, timescale: 30); layout.instructions = instructions; exporter.videoComposition = layout
 if let last { let length = CMTimeMinimum(cursor, CMTime(seconds: last, preferredTimescale: 600)); exporter.timeRange = CMTimeRange(start: cursor - length, duration: length) }
 let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
 exporter.outputURL = url; exporter.outputFileType = .mp4
 await exporter.export()
 guard exporter.status == .completed else { throw exporter.error ?? NSError(domain: "Export failed", code: 3) }
 try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url) }
 try? FileManager.default.removeItem(at: url); done(nil)
 } catch { done(error.localizedDescription) }
 }
 }
}
