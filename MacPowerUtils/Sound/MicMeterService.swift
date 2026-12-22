import Accelerate
import AVFAudio
import Dispatch
import os

actor MicMeterService {
    private let queue = DispatchSerialQueue(label: "MacPowerUtils.MicMeter")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    func monitor(
        deviceID: AudioDevice.ID,
        onLevel: @MainActor @Sendable (Double) -> Void
    ) async throws {
        try Task.checkCancellation()
        let engine = AVAudioEngine()
        let input = engine.inputNode
        try input.auAudioUnit.setDeviceID(deviceID)

        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0, format.commonFormat == .pcmFormatFloat32 else {
            throw MeterError.inputUnavailable
        }

        let peak = OSAllocatedUnfairLock<Float?>(initialState: nil)
        input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
            guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
            var bufferPeak: Float = 0
            for channel in 0..<Int(buffer.format.channelCount) {
                var channelPeak: Float = 0
                vDSP_maxmgv(channels[channel], vDSP_Stride(buffer.stride), &channelPeak, vDSP_Length(buffer.frameLength))
                bufferPeak = max(bufferPeak, channelPeak)
            }
            // Publish only the peak and never block the audio callback on the reader.
            let measuredPeak = bufferPeak
            _ = peak.withLockIfAvailable { $0 = max($0 ?? 0, measuredPeak) }
        }
        defer {
            engine.stop()
            input.removeTap(onBus: 0)
        }
        try Task.checkCancellation()
        try engine.start()

        var lastSample = ContinuousClock.now
        while true {
            try await Task.sleep(for: .milliseconds(80))
            guard engine.isRunning else { throw MeterError.inputUnavailable }
            let reading = peak.withLock { peak in
                defer { peak = nil }
                return peak
            }
            if let reading {
                lastSample = .now
                await onLevel(20 * log10(Double(min(reading, 1))))
            } else if lastSample.duration(to: .now) >= .seconds(2) {
                throw MeterError.inputUnavailable
            }
        }
    }

    private enum MeterError: Error {
        case inputUnavailable
    }
}
