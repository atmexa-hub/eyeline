import AVFoundation
import CoreAudio
import Foundation
import os

struct MicDevice: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
}

enum VoiceMonitorError: Error {
    case noInput
    case deviceMissing
}

@MainActor
final class VoiceMonitor {
    static let shared = VoiceMonitor()

    private let engine = AVAudioEngine()
    private let levels = LevelBox()
    private let log = Logger(subsystem: "com.eyeline.app", category: "voice")
    private var tapInstalled = false

    private(set) var running = false
    private(set) var displayName = "System Default"
    private(set) var lastError: String?
    /// Latest RMS, published on the main actor. The audio thread never writes this.
    private(set) var level: Double = 0

    private init() {}

    func currentRMS() -> Double {
        level
    }

    func microphones() -> [MicDevice] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone],
            mediaType: .audio,
            position: .unspecified
        )
        return discovery.devices.map { MicDevice(id: $0.uniqueID, name: $0.localizedName) }
    }

    func prepare() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func start() throws {
        stop()
        lastError = nil
        let input = engine.inputNode
        let settings = AppModel.shared.settings
        if settings.microphoneID.isEmpty {
            displayName = AVCaptureDevice.default(for: .audio)?.localizedName ?? "System Default"
        } else if !selectDevice(uniqueID: settings.microphoneID) {
            displayName = "System Default"
            lastError = "The chosen microphone is unavailable. Using the system default."
        }

        var format = input.outputFormat(forBus: 0)
        if format.sampleRate == 0 || format.channelCount == 0 {
            engine.prepare()
            format = input.outputFormat(forBus: 0)
        }
        guard format.sampleRate > 0, format.channelCount > 0 else {
            lastError = "No audio input is available."
            throw VoiceMonitorError.noInput
        }

        // The tap runs on AVAudioEngine's realtime queue. Build it outside this
        // main-actor method so the closure is not main-actor isolated.
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.makeTap(levels: levels))
        tapInstalled = true
        engine.prepare()
        try engine.start()
        running = true
    }

    func stop() {
        running = false
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        if engine.isRunning {
            engine.stop()
        }
        engine.reset()
        levels.reset()
        level = 0
    }

    func restartIfRunning() {
        guard running else { return }
        do {
            try start()
        } catch {
            lastError = error.localizedDescription
            log.error("Microphone restart failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    @discardableResult
    private func selectDevice(uniqueID: String) -> Bool {
        guard let deviceID = Self.deviceID(forUID: uniqueID) else { return false }
        guard let unit = engine.inputNode.audioUnit else { return false }
        var selected = deviceID
        let status = AudioUnitSetProperty(
            unit,
            kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global,
            0,
            &selected,
            UInt32(MemoryLayout<AudioDeviceID>.size)
        )
        guard status == noErr else {
            log.error("Audio device selection failed: \(status)")
            return false
        }
        displayName = microphones().first(where: { $0.id == uniqueID })?.name ?? "Microphone"
        return true
    }

    private func publishLevel(_ rms: Float) {
        guard running else {
            level = 0
            return
        }
        level = Double(rms)
    }

    /// RMS is computed on the audio thread. Only a coalesced hop publishes it.
    private nonisolated static func makeTap(levels: LevelBox) -> AVAudioNodeTapBlock {
        let tap: AVAudioNodeTapBlock = { buffer, _ in
            let rms = rms(of: buffer)
            guard levels.store(rms) else { return }
            DispatchQueue.main.async {
                let snapshot = levels.takeForPublish()
                MainActor.assumeIsolated {
                    VoiceMonitor.shared.publishLevel(snapshot)
                }
            }
        }
        return tap
    }

    private nonisolated static func rms(of buffer: AVAudioPCMBuffer) -> Float {
        guard let channels = buffer.floatChannelData else { return 0 }
        let frames = Int(buffer.frameLength)
        let count = Int(buffer.format.channelCount)
        guard frames > 0, count > 0 else { return 0 }
        var sum: Float = 0
        for channel in 0..<count {
            let samples = channels[channel]
            for index in 0..<frames {
                let sample = samples[index]
                sum += sample * sample
            }
        }
        return sqrt(sum / Float(frames * count))
    }

    private nonisolated static func deviceID(forUID uid: String) -> AudioDeviceID? {
        var uidString: CFString = uid as CFString
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status: OSStatus = withUnsafeMutablePointer(to: &uidString) { uidPointer in
            withUnsafeMutablePointer(to: &deviceID) { devicePointer in
                var translation = AudioValueTranslation(
                    mInputData: UnsafeMutableRawPointer(uidPointer),
                    mInputDataSize: UInt32(MemoryLayout<CFString>.size),
                    mOutputData: UnsafeMutableRawPointer(devicePointer),
                    mOutputDataSize: UInt32(MemoryLayout<AudioDeviceID>.size)
                )
                var size = UInt32(MemoryLayout<AudioValueTranslation>.size)
                return AudioObjectGetPropertyData(
                    AudioObjectID(kAudioObjectSystemObject),
                    &address,
                    0,
                    nil,
                    &size,
                    &translation
                )
            }
        }
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }
}

private final class LevelBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Float = 0

    /// Stores the latest sample. Returns true when the caller should schedule one main-actor publish.
    func store(_ newValue: Float) -> Bool {
        lock.lock()
        value = newValue
        let schedule = !publishQueued
        publishQueued = true
        lock.unlock()
        return schedule
    }

    func takeForPublish() -> Float {
        lock.lock()
        defer { lock.unlock() }
        publishQueued = false
        return value
    }

    func reset() {
        lock.lock()
        value = 0
        publishQueued = false
        lock.unlock()
    }

    private var publishQueued = false
}
