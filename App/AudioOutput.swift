import AVFoundation
import EmulatorKit

final class AudioOutput {
    private let engine = AVAudioEngine()

    init(sampleRate: Double) throws {
        try AVAudioSession.sharedInstance().setCategory(.playback)
        try AVAudioSession.sharedInstance().setActive(true)

        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let capacity = 4096
        let scratch = UnsafeMutablePointer<Int16>.allocate(capacity: capacity * 2)
        scratch.initialize(repeating: 0, count: capacity * 2)
        let owner = Scratch(scratch)

        let source = AVAudioSourceNode(format: format) { _, _, frameCount, list in
            let wanted = min(Int(frameCount), capacity)
            let read = Emulator.readAudio(into: owner.pointer, frames: wanted)
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            for (channel, buffer) in buffers.enumerated() {
                let out = buffer.mData!.assumingMemoryBound(to: Float.self)
                for i in 0..<Int(frameCount) {
                    out[i] = i < read ? Float(owner.pointer[i * 2 + channel]) / 32768 : 0
                }
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        try engine.start()
    }

    func pause() { engine.pause() }
    func resume() { try? engine.start() }

    private final class Scratch {
        let pointer: UnsafeMutablePointer<Int16>
        init(_ pointer: UnsafeMutablePointer<Int16>) { self.pointer = pointer }
        deinit { pointer.deallocate() }
    }
}
