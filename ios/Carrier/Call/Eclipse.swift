import MetalKit
import SwiftUI

/// The figure of a call: a black disc with the light behind it. The disc is always the same circle and stays still: only the light moves.
/// While the call gets ready the light shows past one side of the disc, a crescent that goes around it, and it closes with a flash when the call is answered. Then the ring of light is what lives: white with the voice of the person, a flash that goes around when it thinks, blue and wider with Carrier's voice.
struct Eclipse: UIViewRepresentable {
    enum Mode: CaseIterable { case joining, hearing, thinking, speaking, asking, off }

    let mode: Mode
    /// The room it stands in the middle of, inside this view, which it fills so that its light is cut nowhere. It goes from one to the next by itself.
    let place: CGRect
    /// How loud the voice of now is, from 0 to 1, read at every frame.
    let level: @MainActor () -> Float
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeCoordinator() -> EclipseRenderer? { EclipseRenderer(on: MTLCreateSystemDefaultDevice()) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator?.device)
        view.colorPixelFormat = .bgra8Unorm
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false
        // light has no fine detail: twice the points is enough, and spares the battery
        view.contentScaleFactor = 2
        view.isAccessibilityElement = false
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        guard let renderer = context.coordinator else { return }
        (renderer.mode, renderer.level, renderer.isStill, renderer.place) = (mode, level, reduceMotion, place)
        (view.isPaused, view.enableSetNeedsDisplay) = (reduceMotion, reduceMotion)
        if reduceMotion { view.setNeedsDisplay() }
    }
}

@MainActor final class EclipseRenderer: NSObject, MTKViewDelegate {
    /// What the shader reads, in its order.
    private struct Frame {
        /// How much there is of hearing, thinking, speaking and asking: a mode melts into the next.
        var modes = SIMD4<Float>()
        var glow = SIMD4<Float>()
        var edge = SIMD4<Float>()
        /// Where its middle is and half the side of its square, in pixels.
        var middle = SIMD2<Float>()
        var half: Float = 1
        var time: Float = 0
        var level: Float = 0
        /// Where the flash of thinking is.
        var turn: Float = 0
        /// How far the crown has turned.
        var spin: Float = 0
        /// How much it is still getting ready, from 0 to 1.
        var ready: Float = 0
        /// The flash of the moment the call is answered, which goes out.
        var flash: Float = 0
    }

    let device: any MTLDevice
    var mode = Eclipse.Mode.joining {
        didSet { if oldValue == .joining, mode != .joining, mode != .off, isStill == false { spark = 1 } }
    }
    var level: @MainActor () -> Float = { 0 }
    var place = CGRect.zero
    /// Reduce Motion: one picture for each mode.
    var isStill = false
    private let queue: any MTLCommandQueue
    private let pipeline: any MTLRenderPipelineState
    private var frame = Frame()
    private var last: CFTimeInterval?
    /// The modes, the two colours and how much it is getting ready, and how fast they change: a state starts and ends softly, also when another comes before it is there.
    private var look = SIMD16<Float>()
    private var change = SIMD16<Float>()
    /// What lights the flash, which follows it so that it swells and does not jump.
    private var spark: Float = 0
    /// The middle and half the side, in points, and how fast they change: it moves as on a spring.
    private var at = SIMD3<Float>()
    private var speed = SIMD3<Float>()

    /// None on a device with no Metal: the call goes on with its words alone.
    init?(on device: (any MTLDevice)?) {
        // compiled here, so that a build needs no Metal toolchain
        guard let device, let queue = device.makeCommandQueue(), let library = try? device.makeLibrary(source: Self.source, options: nil) else { return nil }
        let shape = MTLRenderPipelineDescriptor()
        shape.vertexFunction = library.makeFunction(name: "whole")
        shape.fragmentFunction = library.makeFunction(name: "eclipse")
        shape.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: shape) else { return nil }
        (self.device, self.queue, self.pipeline) = (device, queue, pipeline)
        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        // the call goes on in the background, where nothing may be drawn
        guard place.width > 0, UIApplication.shared.applicationState != .background, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        step()
        let scale = Float(view.drawableSize.width / view.bounds.width)
        (frame.middle, frame.half) = (SIMD2(at.x, at.y) * scale, at.z * scale)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&frame, length: MemoryLayout<Frame>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    private func step() {
        let now = CACurrentMediaTime()
        let passed = Float(min(0.05, now - (last ?? now)))
        let isFirst = last == nil
        last = now
        let wanted = Self.look(mode)
        if isStill || isFirst { (look, change) = (wanted, .zero) }
        change += ((wanted - look) * 30 - change * 11) * passed
        look += change * passed
        (frame.modes, frame.glow, frame.edge, frame.ready) = (look.lowHalf.lowHalf, look.lowHalf.highHalf, look.highHalf.lowHalf, max(0, look[12]))
        spark *= exp(-passed * 2)
        frame.flash += (spark - frame.flash) * (1 - exp(-passed * 5))
        let goal = SIMD3(Float(place.midX), Float(place.midY), Float(min(place.width, place.height) / 2))
        if isStill || isFirst { (at, speed) = (goal, .zero) }
        let loud = isStill ? 0.4 : level()
        // it jumps with a voice and falls slowly
        frame.level += (loud - frame.level) * (isStill ? 1 : min(1, passed * (loud > frame.level ? 20 : 6)))
        guard isStill == false else { return }
        speed += ((goal - at) * 85 - speed * 12.5) * passed
        at += speed * passed
        frame.time = (frame.time + passed).truncatingRemainder(dividingBy: 3600)
        frame.turn = (frame.turn + passed * (0.6 + 2.6 * frame.modes.y + 0.9 * frame.ready)).truncatingRemainder(dividingBy: 2 * .pi)
        frame.spin = (frame.spin + passed * (0.10 + 0.9 * frame.level * (frame.modes.x + frame.modes.z) + 0.5 * frame.modes.y)).truncatingRemainder(dividingBy: 2 * .pi)
    }

    private static func look(_ mode: Eclipse.Mode) -> SIMD16<Float> {
        func color(_ hex: UInt32) -> SIMD4<Float> { [Float(hex >> 16 & 255), Float(hex >> 8 & 255), Float(hex & 255), 255] / 255 }
        func look(_ modes: SIMD4<Float>, _ glow: UInt32, _ edge: UInt32, ready: Float = 0) -> SIMD16<Float> {
            SIMD16(lowHalf: SIMD8(lowHalf: modes, highHalf: color(glow)), highHalf: SIMD8(lowHalf: color(edge), highHalf: [ready, 0, 0, 0]))
        }
        return switch mode {
        case .joining: look([0, 0, 0, 0], 0x1F6FE5, 0x8CC4FF, ready: 1)
        case .hearing: look([1, 0, 0, 0], 0xFFFFFF, 0xC9D3E2)
        case .thinking: look([0, 1, 0, 0], 0x1677FF, 0x29C5FF)
        case .speaking: look([0, 0, 1, 0], 0x1677FF, 0x29C5FF)
        case .asking: look([0, 0, 0, 1], 0xFF9A1F, 0xFFC04D)
        case .off: look([0, 0, 0, 0], 0x3F434C, 0x33363D)
        }
    }

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct Frame { float4 modes, glow, edge; float2 middle; float half_, time, level, turn, spin, ready, flash; };

    vertex float4 whole(uint i [[vertex_id]]) { return float4(i == 1 ? 3.0 : -1.0, i == 2 ? 3.0 : -1.0, 0.0, 1.0); }

    static float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
    static float noise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
    }
    static float cloud(float2 p) {
        float sum = 0.0, part = 0.5;
        for (int i = 0; i < 4; i++) { sum += part * noise(p); p = float2x2(1.6, 1.2, -1.2, 1.6) * p + 7.0; part *= 0.5; }
        return sum;
    }

    fragment float4 eclipse(float4 at [[position]], constant Frame &f [[buffer(0)]]) {
        float2 p = (at.xy - f.middle) / f.half_ * float2(1, -1);
        float r = length(p);
        if (r > 1.7) return float4(0, 0, 0, 1);
        float hearing = f.modes.x, thinking = f.modes.y, speaking = f.modes.z, asking = f.modes.w, t = f.time, disc = 0.42;
        float voice = f.level * (hearing + speaking);
        float2 way = p / max(r, 0.0001);
        float2 turned = float2x2(cos(f.spin), sin(f.spin), -sin(f.spin), cos(f.spin)) * way;
        float angle = atan2(p.y, p.x);
        // More light comes out here than there.
        float flow = smoothstep(0.2, 0.8, noise(turned * 1.5 + float2(t * 0.9, 4.0 - t * 0.7)));
        float away = r - disc;
        float n = cloud(turned * 2.2 + float2(t * 0.35, -t * 0.27));
        float rays = pow(cloud(turned * 6.0 + float2(-t * 0.45, r * 1.6 - t * 1.1)), 2.0) * 3.0;
        // Long streamers in a few directions, which change with the voice.
        float streamers = smoothstep(0.42, 0.78, cloud(turned * 1.5 + float2(t * 0.5, 9.0 - t * 0.4)));
        float power = 0.55 + hearing * (0.25 + 1.3 * f.level) * (0.35 + rays) + speaking * (0.4 + 1.35 * f.level) * (0.55 + 0.9 * n);
        // Thinking: a flash with its tail, and a fainter one across it. Asking: one bright point at the top, which beats.
        float behind = fract((f.turn - angle) / 6.28318531), across = fract(behind + 0.5);
        float flash = 0.06 + (2.9 * pow(1.0 - behind, 5.0) * smoothstep(0.0, 0.07, behind)) + 0.9 * pow(1.0 - across, 9.0) * smoothstep(0.0, 0.07, across);
        float bead = 0.22 + (2.2 + 0.7 * sin(t * 3.4)) * pow(0.5 + 0.5 * way.y, 26.0);
        float around = mix(mix(1.0, flash, thinking), bead, asking);
        // Getting ready: the light shows only on the side where it stands out from behind the disc, and spreads from there all around as the call is answered.
        float2 side = float2(cos(f.turn), -sin(f.turn));
        around *= mix(1.0, 0.8, f.ready) * pow(max(0.5 + 0.5 * dot(way, side), 0.0001), 6.0 * f.ready);
        float reach = 16.0 - (8.0 + 3.5 * streamers) * voice - 3.0 * thinking - 3.0 * asking;
        // Nothing shines over the disc: its edge is one pixel wide, in every state.
        float edge = smoothstep(-0.75, 0.75, away * f.half_);
        float halo = exp(-max(away, 0.0) * max(reach, 3.5)) * (0.35 + 0.9 * n + 0.8 * streamers * voice) * edge * power * around;
        // The ring: thin at rest, and wide and bright where the voice comes out.
        float wide = 1.0 + flow * (0.8 + 9.0 * voice + 1.2 * thinking) + 2.5 * f.flash;
        float rim = exp(-max(away, 0.0) * 85.0 / wide) * edge * around * (0.75 + 0.5 * power) * (0.55 + (0.7 + 1.3 * voice) * flow + 1.6 * f.flash);
        float uncovered = f.ready * (0.024 + 0.006 * sin(t * 1.5));
        float crescent = smoothstep(0.004, -0.004, length(p - side * uncovered) - disc) * edge * f.ready;
        halo *= 1.0 + 1.5 * f.flash;
        float3 light = mix(f.glow.rgb, f.edge.rgb, clamp(n * 1.3 - 0.1 + rim * 0.3, 0.0, 1.0)) * halo * 1.25 + mix(f.edge.rgb, float3(1), 0.55) * (rim + 1.6 * crescent);
        light = 1.0 - exp(-light * smoothstep(1.7, 0.9, r) * 1.35);
        // a grain too fine to see, so that the fade has no bands
        light += (hash(at.xy) - 0.5) / 255.0 * smoothstep(0.0, 0.02, light.b);
        return float4(max(light, 0.0), 1.0);
    }
    """
}
