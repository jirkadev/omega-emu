import EmulatorKit
import MetalKit
import SwiftUI

/// Drives the emulator from the display refresh and draws each frame.
struct GameView: UIViewRepresentable {
    let emulator: Emulator
    let input: InputState

    func makeCoordinator() -> Renderer { Renderer(emulator: emulator, input: input) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.preferredFramesPerSecond = 60
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {}

    static func dismantleUIView(_ view: MTKView, coordinator: Renderer) {
        view.isPaused = true
        view.delegate = nil
    }
}

final class Renderer: NSObject, MTKViewDelegate {
    let device = MTLCreateSystemDefaultDevice()!
    private let emulator: Emulator
    private let input: InputState
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var texture: MTLTexture?
    private var lastTime: CFTimeInterval?
    private var pending = 0.0

    private static let shaders = """
    #include <metal_stdlib>
    using namespace metal;
    struct Vertex { float4 position [[position]]; float2 uv; };
    vertex Vertex vertexMain(uint id [[vertex_id]]) {
        float2 uv = float2(id & 1, id >> 1);
        return { float4(uv.x * 2 - 1, 1 - uv.y * 2, 0, 1), uv };
    }
    fragment float4 fragmentMain(Vertex in [[stage_in]], texture2d<float> image [[texture(0)]]) {
        constexpr sampler nearest(filter::nearest);
        return image.sample(nearest, in.uv);
    }
    """

    init(emulator: Emulator, input: InputState) {
        self.emulator = emulator
        self.input = input
        queue = device.makeCommandQueue()!
        let library = try! device.makeLibrary(source: Self.shaders, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "vertexMain")
        descriptor.fragmentFunction = library.makeFunction(name: "fragmentMain")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try! device.makeRenderPipelineState(descriptor: descriptor)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        advance()
        guard let frame = emulator.frame, let drawable = view.currentDrawable,
              let pass = view.currentRenderPassDescriptor,
              let commands = queue.makeCommandBuffer(),
              let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        if texture?.width != frame.width || texture?.height != frame.height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .b5g6r5Unorm, width: frame.width, height: frame.height, mipmapped: false)
            texture = device.makeTexture(descriptor: descriptor)
        }
        texture?.replace(region: MTLRegionMake2D(0, 0, frame.width, frame.height), mipmapLevel: 0,
                         withBytes: frame.pixels, bytesPerRow: frame.bytesPerRow)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(texture, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
    }

    /// Runs as many emulated frames as real time calls for, so PAL (50 Hz) games keep their speed.
    private func advance() {
        let now = CACurrentMediaTime()
        let elapsed = lastTime.map { min(now - $0, 0.05) } ?? 1 / emulator.framesPerSecond
        lastTime = now
        pending += elapsed * emulator.framesPerSecond
        emulator.setButtons(input.pressed)
        // The half-frame margin stops timer jitter from causing skipped and doubled frames.
        while pending >= 0.5 {
            emulator.runFrame()
            pending -= 1
        }
    }
}
