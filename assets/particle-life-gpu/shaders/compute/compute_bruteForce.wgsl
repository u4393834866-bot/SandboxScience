struct Particles { data: array<vec2<f32>> };
struct Types { data: array<u32> };
struct InteractionMatrix { data: array<u32> };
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
    thermalPressureStrength: f32,
};
struct Particle {
    x : f32,
    y : f32,
    vx : f32,
    vy : f32,
    particleType : f32,
}

fn get_interaction(index: u32, numTypes: u32) -> vec3<f32> {
    let word = interactions.data[index];
    let rule = (f32((word >> 0u) & 0xFFu) / 255.0) * 2.0 - 1.0;
    let minR = f32((word >> 8u) & 0xFFu);
    let maxR = f32((word >> 16u) & 0xFFFFu);
    return vec3<f32>(rule, minR, maxR);
}

@group(0) @binding(0) var<storage, read> particles: array<Particle>;
@group(0) @binding(1) var<storage, read_write> particlesDestination : array<Particle>;
@group(0) @binding(2) var<storage, read> interactions: InteractionMatrix;
@group(0) @binding(3) var<storage, read> thermalSource: array<vec4f>;
@group(0) @binding(4) var<storage, read_write> thermalDestination: array<vec4f>;
@group(1) @binding(0) var<uniform> options: SimOptions;
@group(2) @binding(0) var<uniform> deltaTime: f32;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let i = id.x;
    if (i >= options.numParticles) { return; }

    let half_width = options.simWidth * 0.5;
    let half_height = options.simHeight * 0.5;
    let is_wrapping = options.isWallWrap == 1u;

    var particle = particles[i];
    let typeA = u32(particle.particleType);
    var velocitySum = vec2<f32>(0.0, 0.0);
    let ownTemperature = thermalSource[i];
    var thermalFlux = vec4f(0.0);
    var thermalWeightSum = 0.0;
    var crowding = 0.0;
    var compressionHeat = 0.0;

    for (var j = 0u; j < options.numParticles; j = j + 1u) {
        if (i == j) { continue; }

        var other = particles[j];
        let typeB = u32(other.particleType);
        var dx = other.x - particle.x;
        var dy = other.y - particle.y;

        if (is_wrapping) {
            if (dx > half_width) { dx -= options.simWidth; }
            else if (dx < -half_width) { dx += options.simWidth; }
            if (dy > half_height) { dy -= options.simHeight; }
            else if (dy < -half_height) { dy += options.simHeight; }
        }

        let dist = sqrt(dx * dx + dy * dy);
        let index = typeA * options.numTypes + typeB;
        let params = get_interaction(index, options.numTypes);
        let maxR = params.z;
        if (dist > 0.0 && dist < maxR) {
            let minR = params.y;
            let heatRadius = max(options.particleSize * 2.0, minR);
            if (dist < heatRadius) {
                let heatWeight = 1.0 - dist / heatRadius;
                let weight = heatWeight * heatWeight;
                thermalFlux += (thermalSource[j] - ownTemperature) * weight;
                thermalWeightSum += weight;
                crowding += weight;
                if (options.thermalDimensions > 0u) {
                    var pairTemperature = ownTemperature.x + thermalSource[j].x;
                    if (options.thermalDimensions >= 2u) { pairTemperature += ownTemperature.y + thermalSource[j].y; }
                    if (options.thermalDimensions >= 3u) { pairTemperature += ownTemperature.z + thermalSource[j].z; }
                    if (options.thermalDimensions >= 4u) { pairTemperature += ownTemperature.w + thermalSource[j].w; }
                    let meanPairTemperature = pairTemperature / (2.0 * f32(min(options.thermalDimensions, 4u)));
                    let thermalPressure = -options.thermalPressureStrength * meanPairTemperature * weight;
                    velocitySum += vec2<f32>(dx, dy) * (thermalPressure / dist);
                }
            }
            let rule = params.x;
            var force = 0.0;
            if (dist < minR) {
                force = (dist / minR - 1.0) * options.repel;
            } else {
                let mid = (minR + maxR) / 2.0;
                let slope = rule / (mid - minR);
                force = -(slope * abs(dist - mid)) + rule;
            }
            if (dist < minR && force < 0.0) {
                let relativeVelocity = vec2<f32>(other.vx - particle.vx, other.vy - particle.vy);
                let closingSpeed = max(0.0, -dot(relativeVelocity, vec2<f32>(dx, dy) / dist));
                compressionHeat += closingSpeed * closingSpeed * max(options.frictionFactor, 0.0);
            }
            if (force != 0.0) {
                velocitySum.x += dx * (force / dist);
                velocitySum.y += dy * (force / dist);
            }
        }
    }

    let forceFactor = options.forceFactor * deltaTime * 60.0;
    particle.vx += velocitySum.x * forceFactor;
    particle.vy += velocitySum.y * forceFactor;

    particlesDestination[i] = particle;

    var nextTemperature = ownTemperature;
    let dimensions = min(options.thermalDimensions, 4u);
    if (dimensions > 0u) {
        var dimensionMean = ownTemperature.x;
        if (dimensions >= 2u) { dimensionMean += ownTemperature.y; }
        if (dimensions >= 3u) { dimensionMean += ownTemperature.z; }
        if (dimensions >= 4u) { dimensionMean += ownTemperature.w; }
        dimensionMean /= f32(dimensions);
        let dimensionMix = min(max(options.thermalExchangeRate, 0.0) * deltaTime * 60.0, 0.25);
        if (dimensions >= 1u) { nextTemperature.x += (dimensionMean - nextTemperature.x) * dimensionMix; }
        if (dimensions >= 2u) { nextTemperature.y += (dimensionMean - nextTemperature.y) * dimensionMix; }
        if (dimensions >= 3u) { nextTemperature.z += (dimensionMean - nextTemperature.z) * dimensionMix; }
        if (dimensions >= 4u) { nextTemperature.w += (dimensionMean - nextTemperature.w) * dimensionMix; }
        let safeWeight = max(thermalWeightSum, 1.0);
        let exchangeStep = min(max(options.thermalExchangeRate, 0.0) * deltaTime * 60.0, 0.25 / safeWeight);
        nextTemperature += thermalFlux * exchangeStep;
        let densityHeating = max(crowding - 1.0, 0.0) * 0.02 * deltaTime * 60.0;
        let pressureHeating = compressionHeat * 0.0001 * deltaTime * 60.0;
        let heatPerDimension = (densityHeating + pressureHeating) / f32(dimensions);
        if (dimensions >= 1u) { nextTemperature.x = max(0.0, nextTemperature.x + heatPerDimension); }
        if (dimensions >= 2u) { nextTemperature.y = max(0.0, nextTemperature.y + heatPerDimension); }
        if (dimensions >= 3u) { nextTemperature.z = max(0.0, nextTemperature.z + heatPerDimension); }
        if (dimensions >= 4u) { nextTemperature.w = max(0.0, nextTemperature.w + heatPerDimension); }
    }
    thermalDestination[i] = nextTemperature;
};