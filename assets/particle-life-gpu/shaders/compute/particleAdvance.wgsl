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

    // Dimension-aware thermal impulse. 0D has no translational degrees of freedom.
    // 1D shares one reservoir across both visible axes; 2D uses independent axes.
    // 3D projects a shared hidden-axis fluctuation into X/Y (correlated motion).
    // 4D projects two orthogonal pairs of fluctuations into X/Y.
    let dimensions = options.thermalDimensions;
    if (dimensions > 0u) {
        let t1 = max(options.thermalTemperature1, 0.0);
        let t2 = max(options.thermalTemperature2, 0.0);
        let t3 = max(options.thermalTemperature3, 0.0);
        let t4 = max(options.thermalTemperature4, 0.0);
        let seed = id.x ^ bitcast<u32>(particle.x) ^ (bitcast<u32>(particle.y) * 0x9e3779b9u) ^ bitcast<u32>(particle.vx + particle.vy);
        let damping = max(1.0 - dt.friction * dt.friction, dt.deltaTime * 60.0);
        let scale = sqrt(6.0 * damping);
        let n1 = thermalNoise(seed);
        let n2 = thermalNoise(seed ^ 0x68bc21ebu);
        if (dimensions == 1u) {
            let impulse = scale * sqrt(t1);
            particle.vx += impulse * n1;
            particle.vy += impulse * n2;
        } else if (dimensions == 2u) {
            particle.vx += scale * sqrt(t1) * n1;
            particle.vy += scale * sqrt(t2) * n2;
        } else if (dimensions == 3u) {
            let n3 = thermalNoise(seed ^ 0xb5297a4du);
            // Project the third, hidden thermal axis into both screen axes.
            particle.vx += scale * (sqrt(t1) * n1 - sqrt(t3) * n3) * 0.70710678;
            particle.vy += scale * (sqrt(t2) * n2 - sqrt(t3) * n3) * 0.70710678;
        } else {
            let n3 = thermalNoise(seed ^ 0xb5297a4du);
            let n4 = thermalNoise(seed ^ 0x1b56c4e9u);
            // Orthogonal pair projections: (1,3) -> X and (2,4) -> Y.
            particle.vx += scale * (sqrt(t1) * n1 + sqrt(t3) * n3) * 0.70710678;
            particle.vy += scale * (sqrt(t2) * n2 + sqrt(t4) * n4) * 0.70710678;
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