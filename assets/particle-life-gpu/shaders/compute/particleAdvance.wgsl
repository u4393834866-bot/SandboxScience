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
};
struct Particle {
    x : f32,
    y : f32,
    vx : f32,
    vy : f32,
    particleType : f32,
}
struct DeltaTime {
    deltaTime: f32,
    friction: f32, // pre-computed pow(1 - frictionFactor, deltaTime * 60) on the CPU
}

@group(0) @binding(0) var<storage, read_write> particles : array<Particle>;
@group(1) @binding(0) var<uniform> options : SimOptions;
@group(2) @binding(0) var<uniform> dt: DeltaTime;

fn thermalHash(value: u32) -> u32 {
    var x = value;
    x = x ^ (x >> 16u);
    x = x * 0x7feb352du;
    x = x ^ (x >> 15u);
    x = x * 0x846ca68bu;
    x = x ^ (x >> 16u);
    return x;
}

// Sum of two independent uniform values gives a cheap triangular noise
// distribution with zero mean and variance 1/6.
fn thermalNoise(seed: u32) -> f32 {
    let a = f32(thermalHash(seed) & 0x00ffffffu) / 16777215.0;
    let b = f32(thermalHash(seed ^ 0x9e3779b9u) & 0x00ffffffu) / 16777215.0;
    return a + b - 1.0;
}

@compute @workgroup_size(64)
fn particleAdvance(@builtin(global_invocation_id) id : vec3u) {
    if (id.x >= options.numParticles) { return; }

    let width = options.simWidth;
    let height = options.simHeight;

    var particle = particles[id.x];

    particle.vx *= dt.friction;
    particle.vy *= dt.friction;

    // Langevin thermostat: each temperature controls one velocity axis in 2D mode.
    // In 1D mode, the single temperature is shared by both spatial axes.
    // Keep all random work out of the default (zero-temperature) path.
    let temperatureX = max(options.thermalTemperature1, 0.0);
    let temperatureY = select(temperatureX, max(options.thermalTemperature2, 0.0), options.thermalDimensions > 1u);
    if (temperatureX > 0.0 || temperatureY > 0.0) {
        let seed = id.x
            ^ bitcast<u32>(particle.x)
            ^ (bitcast<u32>(particle.y) * 0x9e3779b9u)
            ^ bitcast<u32>(particle.vx + particle.vy);
        // Preserve the thermostat response when friction is nonzero, but do not
        // completely disable thermal motion at zero friction. In the frictionless
        // limit, use a timestep-scaled random impulse so the diffusion stays finite.
        let damping = max(1.0 - dt.friction * dt.friction, dt.deltaTime * 60.0);
        let noiseScale = sqrt(6.0 * damping);
        if (temperatureX > 0.0) {
            particle.vx += noiseScale * sqrt(temperatureX) * thermalNoise(seed);
        }
        if (temperatureY > 0.0) {
            particle.vy += noiseScale * sqrt(temperatureY) * thermalNoise(seed ^ 0x68bc21ebu);
        }
    }

    particle.x += particle.vx * dt.deltaTime * options.coordinateScale;
    particle.y += particle.vy * dt.deltaTime * options.coordinateScale;

    if (options.isWallRepel == 1u) {
        let margin = options.particleSize;
        if (particle.x < margin || particle.x > width - margin) {
          particle.vx *= -1.0;
          particle.x = clamp(particle.x, margin, width - margin);
        }
        if (particle.y < margin || particle.y > height - margin) {
          particle.vy *= -1.0;
          particle.y = clamp(particle.y, margin, height - margin);
        }
    } else if (options.isWallWrap == 1u) {
        if (particle.x < 0.0) { particle.x += width; }
        else if (particle.x >= width) { particle.x -= width; }
        if (particle.y < 0.0) { particle.y += height; }
        else if (particle.y >= height) { particle.y -= height; }
    }

    particles[id.x] = particle;
}