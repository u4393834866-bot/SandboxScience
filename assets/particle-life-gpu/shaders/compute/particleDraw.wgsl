struct SimOptions {
    simWidth: f32,
    simHeight: f32,
    gridWidth: u32,
    gridHeight: u32,
    cellSize: f32,
    numParticles: u32,
    numTypes: u32,
    particleSize: f32,
    particleOpacity: f32,
    isWallRepel: u32,
    isWallWrap: u32,
    forceFactor: f32,
    frictionFactor: f32,
    repel: f32,
    extendedGridWidth: u32,
    extendedGridHeight: u32,
    gridOffsetX: u32,
    gridOffsetY: u32,
    mirrorWrapCount: u32,
    cellSubdivisions: u32,
    coordinateScale: f32,
    thermalTemperature1: f32,
    thermalTemperature2: f32,
    thermalDimensions: u32,
    thermalTemperature3: f32,
    thermalTemperature4: f32,
    thermalExchangeRate: f32,
};
struct Particle {
    x : f32,
    y : f32,
    vx : f32,
    vy : f32,
    particleType : f32,
}
struct BrushOptions {
    brushClipX: f32,
    brushClipY: f32,
    brushVx: f32,
    brushVy: f32,
    brushRadius: f32,
    brushForce: f32,
    brushDirectionalForce: f32,
}
struct BrushTypes {
    count: u32,
    types: array<u32>,
};
struct Camera {
    centerX: f32,
    centerY: f32,
    scaleX: f32,
    scaleY: f32,
};

fn pcgHash(input: u32) -> u32 {
    var state = input * 747796405u + 2891336453u;
    let word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}
fn randomFloat(seed: ptr<function, u32>) -> f32 {
    *seed = pcgHash(*seed);
    return f32(*seed) / 4294967296.0;
}

@group(0) @binding(0) var<storage, read_write> particleBuffer: array<Particle>;
@group(0) @binding(1) var<storage, read_write> thermalBuffer: array<vec4f>;
@group(1) @binding(0) var<uniform> simOptions: SimOptions;
@group(2) @binding(0) var<uniform> brushOptions: BrushOptions;
@group(2) @binding(1) var<storage, read> brushTypes: BrushTypes;
@group(2) @binding(2) var<uniform> camera: Camera;

@compute @workgroup_size(64)
fn drawParticles(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let index = simOptions.numParticles + global_id.x;

    let brushX = camera.centerX + brushOptions.brushClipX / camera.scaleX;
    let brushY = camera.centerY + brushOptions.brushClipY / camera.scaleY;

    var brushPos = vec2<f32>(brushX, brushY);
    if (simOptions.isWallWrap == 1u) {
        let simSize = vec2<f32>(simOptions.simWidth, simOptions.simHeight);
        brushPos = (fract(brushPos / simSize) * simSize);
    }
    // Bitcast preserves a stable seed even when world coordinates are
    // extremely large; float-to-u32 conversion can overflow at extreme zoom.
    var seed = index ^ bitcast<u32>(brushX) ^ (bitcast<u32>(brushY) * 747796405u);
    let angle = randomFloat(&seed) * 2.0 * 3.1415926535;
    let radius = randomFloat(&seed) * brushOptions.brushRadius;
    let posX = brushPos.x + cos(angle) * radius;
    let posY = brushPos.y + sin(angle) * radius;

    var particleType: f32;
    if (brushTypes.count == 0u) {
        particleType = floor(randomFloat(&seed) * f32(simOptions.numTypes));
    } else {
        let typeIndex = u32(floor(randomFloat(&seed) * f32(brushTypes.count)));
        particleType = f32(brushTypes.types[typeIndex]);
    }

    particleBuffer[index] = Particle(posX, posY, 0.0, 0.0, particleType);
    thermalBuffer[index] = vec4f(max(simOptions.thermalTemperature1, 0.0), max(simOptions.thermalTemperature2, 0.0), max(simOptions.thermalTemperature3, 0.0), max(simOptions.thermalTemperature4, 0.0));
}