struct Interaction {
    rule: f32,
    minR: f32,
    maxR: f32,
    magneticForce: f32,
    magneticRadius: f32,
    magneticShape: f32,
    chargeProduct: f32,
};
struct Particle { x: f32, y: f32, vx: f32, vy: f32, particleType: f32 };
struct SimOptions {
    simWidth: f32, simHeight: f32, gridWidth: u32, gridHeight: u32,
    cellSize: f32, numParticles: u32, numTypes: u32, particleSize: f32,
    particleOpacity: f32, isWallRepel: u32, isWallWrap: u32, forceFactor: f32,
    frictionFactor: f32, repel: f32, extendedGridWidth: u32, extendedGridHeight: u32,
    gridOffsetX: u32, gridOffsetY: u32, mirrorWrapCount: u32,
};
struct Camera { centerX: f32, centerY: f32, scaleX: f32, scaleY: f32 };
@group(0) @binding(0) var<storage, read> particles: array<Particle>;
@group(0) @binding(1) var<storage, read> interactions: array<Interaction>;
@group(1) @binding(0) var<uniform> options: SimOptions;
@group(2) @binding(0) var<uniform> camera: Camera;

const QUAD = array<vec2<f32>, 4>(
    vec2<f32>(-1.0, -1.0), vec2<f32>(1.0, -1.0),
    vec2<f32>(-1.0, 1.0), vec2<f32>(1.0, 1.0)
);
struct VertexOutput {
    @builtin(position) position: vec4<f32>,
    @location(0) local: vec2<f32>,
    @location(1) shape: f32,
};
@vertex
fn vertexMain(@builtin(instance_index) instanceIndex: u32, @builtin(vertex_index) vertexIndex: u32) -> VertexOutput {
    let particleIndex = instanceIndex * 8u;
    if (particleIndex >= options.numParticles) {
        return VertexOutput(vec4f(2.0, 2.0, 0.0, 1.0), vec2f(0.0), 0.0);
    }
    let particle = particles[particleIndex];
    let typeId = u32(particle.particleType);
    let base = typeId * options.numTypes;
    let field = interactions.data[base];
    var active = false;
    for (var target = 0u; target < options.numTypes; target += 1u) {
        if (abs(interactions.data[base + target].magneticForce) > 0.000001) { active = true; }
    }
    if (!active || field.magneticRadius <= 0.0) {
        return VertexOutput(vec4f(2.0, 2.0, 0.0, 1.0), vec2f(0.0), field.magneticShape);
    }
    let radius = field.magneticRadius;
    let local = QUAD[vertexIndex];
    let world = vec2f(particle.x, particle.y) + local * radius;
    let center = vec2f(camera.centerX, camera.centerY);
    let scale = vec2f(camera.scaleX, -camera.scaleY);
    let clip = (world - center) * scale;
    return VertexOutput(vec4f(clip, 0.0, 1.0), local, field.magneticShape);
}
@fragment
fn fragmentMain(in: VertexOutput) -> @location(0) vec4<f32> {
    let r = length(in.local);
    if (r > 1.0) { discard; }
    let angle = atan2(in.local.y, in.local.x);
    var line = 0.0;
    if (i32(in.shape) == 2) {
        // Concentric streamlines for the rotational field.
        line = 1.0 - smoothstep(0.035, 0.10, abs(fract(r * 8.0) - 0.5));
    } else if (i32(in.shape) == 1) {
        // Dipole-like curved contour bands (fixed horizontal axis).
        let stream = in.local.y / max(r * r, 0.025);
        line = 1.0 - smoothstep(0.045, 0.13, abs(fract((stream + 3.0) * 0.7) - 0.5));
    } else {
        // Radial spokes with faint circular equipotential rings.
        let spokes = abs(sin(angle * 12.0));
        let rings = abs(fract(r * 7.0) - 0.5);
        line = max(1.0 - smoothstep(0.08, 0.22, spokes), 0.35 * (1.0 - smoothstep(0.03, 0.10, rings)));
    }
    let edgeFade = 1.0 - smoothstep(0.82, 1.0, r);
    let alpha = line * edgeFade * 0.24;
    var color = vec3<f32>(0.18, 0.72, 1.0);
    if (i32(in.shape) == 1) { color = vec3<f32>(0.30, 0.95, 0.82); }
    if (i32(in.shape) == 2) { color = vec3<f32>(0.72, 0.48, 1.0); }
    if (alpha < 0.008) { discard; }
    return vec4<f32>(color, alpha);
}
