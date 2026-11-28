struct Particles { data: array<vec2<f32>> };
struct Types { data: array<u32> };
struct Interaction {
    rule: f32,
    minR: f32,
    maxR: f32,
    magneticForce: f32,
    magneticRadius: f32,
    magneticShape: f32,
    chargeProduct: f32,
};
struct InteractionMatrix { data: array<Interaction> };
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
};
struct Particle {
    x : f32,
    y : f32,
    vx : f32,
    vy : f32,
    particleType : f32,
}

fn get_interaction(index: u32) -> Interaction {
    return interactions.data[index];
}

@group(0) @binding(0) var<storage, read> particles: array<Particle>;
@group(0) @binding(1) var<storage, read_write> particlesDestination : array<Particle>;
@group(0) @binding(2) var<storage, read> interactions: InteractionMatrix;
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
        let params = get_interaction(index);
        let fieldParams = get_interaction(typeB * options.numTypes + typeA);
        let maxR = params.maxR;
        let effectiveMaxR = max(maxR, fieldParams.magneticRadius);
        if (dist > 0.0 && dist < effectiveMaxR) {
            let rule = params.rule;
            let minR = params.minR;
            var force = 0.0;
            if (dist < minR) {
                force = (dist / minR - 1.0) * options.repel;
            } else {
                let mid = (minR + maxR) / 2.0;
                let slope = rule / (mid - minR);
                force = -(slope * abs(dist - mid)) + rule;
            }
            if (dist < maxR && force != 0.0) {
                velocitySum.x += dx * (force / dist);
                velocitySum.y += dy * (force / dist);
            }
            let direction = vec2<f32>(dx, dy) / dist;
            if (dist < fieldParams.magneticRadius && fieldParams.magneticRadius > 0.0) {
                let falloff = 1.0 - dist / fieldParams.magneticRadius;
                let sourceDirection = -direction;
                var fieldDirection = sourceDirection;
                if (i32(fieldParams.magneticShape) == 1) {
                    fieldDirection = vec2<f32>(3.0 * sourceDirection.x * sourceDirection.x - 1.0, 3.0 * sourceDirection.x * sourceDirection.y);
                } else if (i32(fieldParams.magneticShape) == 2) {
                    fieldDirection = vec2<f32>(-sourceDirection.y, sourceDirection.x);
                }
                velocitySum += fieldDirection * fieldParams.magneticForce * falloff;
            }
            if (params.chargeProduct != 0.0) {
                velocitySum += direction * (-params.chargeProduct / max(dist * dist, 1.0));
            }
        }
    }

    let forceFactor = options.forceFactor * deltaTime * 60.0;
    particle.vx += velocitySum.x * forceFactor;
    particle.vy += velocitySum.y * forceFactor;

    particlesDestination[i] = particle;
};