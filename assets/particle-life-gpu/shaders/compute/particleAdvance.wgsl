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

@compute @workgroup_size(64)
fn particleAdvance(@builtin(global_invocation_id) id : vec3u) {
    if (id.x >= options.numParticles) { return; }

    let width = options.simWidth;
    let height = options.simHeight;

    var particle = particles[id.x];

    particle.vx *= dt.friction;
    particle.vy *= dt.friction;

    // Independent stochastic kicks from the two thermal reservoirs.
    let seed = vec3f(particle.x + particle.vx, particle.y + particle.vy, f32(id.x));
    let randomA = fract(sin(dot(seed, vec3f(12.9898, 78.233, 37.719))) * 43758.5453);
    let randomB = fract(sin(dot(seed + vec3f(19.19, 3.17, 7.13), vec3f(39.346, 11.135, 83.155))) * 24634.6345);
    let amplitudeScale = sqrt(max(dt.deltaTime * 60.0, 0.0));
    if (options.thermalTemperature1 > 0.0) {
        let angle1 = randomA * 6.28318530718;
        let amplitude1 = 0.03 * sqrt(options.thermalTemperature1) * amplitudeScale;
        particle.vx += cos(angle1) * amplitude1;
        particle.vy += sin(angle1) * amplitude1;
    }
    if (options.thermalDimensions > 1u && options.thermalTemperature2 > 0.0) {
        let angle2 = randomB * 6.28318530718;
        let amplitude2 = 0.03 * sqrt(options.thermalTemperature2) * amplitudeScale;
        particle.vx += cos(angle2) * amplitude2;
        particle.vy += sin(angle2) * amplitude2;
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