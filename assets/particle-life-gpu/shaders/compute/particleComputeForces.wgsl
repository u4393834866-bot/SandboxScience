struct Interaction { rule: f32, minR: f32, maxR: f32 };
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
struct BinInfo {
    gridSize : vec2i,
    binId : vec2i,
    binIndex : i32,
}

fn getBinInfo(position: vec2f, options: SimOptions) -> BinInfo {
    var gridSize: vec2i;
    var adjustedPosition = position;

    if (options.isWallWrap == 0u && options.isWallRepel == 0u) {
        gridSize = vec2i(i32(options.extendedGridWidth), i32(options.extendedGridHeight));
        adjustedPosition = position + vec2f(f32(options.gridOffsetX) * options.cellSize, f32(options.gridOffsetY) * options.cellSize);
    } else {
        gridSize = vec2i(i32(options.gridWidth), i32(options.gridHeight));
    }

    let binId = vec2i(
        clamp(i32(floor(adjustedPosition.x / options.cellSize)), 0, gridSize.x - 1),
        clamp(i32(floor(adjustedPosition.y / options.cellSize)), 0, gridSize.y - 1)
    );
    let binIndex = binId.y * gridSize.x + binId.x;
    return BinInfo(gridSize, binId, binIndex);
}
fn get_interaction(index: u32) -> vec3<f32> {
    let interaction = interactions.data[index];
    return vec3<f32>(interaction.rule, interaction.minR, interaction.maxR);
}

@group(0) @binding(0) var<storage, read> particlesSource : array<Particle>;
@group(0) @binding(1) var<storage, read_write> particlesDestination : array<Particle>;
@group(0) @binding(2) var<storage, read> binOffset : array<u32>;
@group(0) @binding(3) var<storage, read> interactions: InteractionMatrix;
@group(0) @binding(4) var<storage, read> thermalSource: array<vec4f>;
@group(0) @binding(5) var<storage, read_write> thermalDestination: array<vec4f>;

@group(1) @binding(0) var<uniform> options : SimOptions;
@group(2) @binding(0) var<uniform> deltaTime : f32;

@compute @workgroup_size(64)
fn computeForces(@builtin(global_invocation_id) id : vec3u) {
    if (id.x >= options.numParticles) { return; }

    let half_width = options.simWidth * 0.5;
    let half_height = options.simHeight * 0.5;
    let is_wrapping = options.isWallWrap == 1u;
    let repelForce = options.repel;
    let cellSubdivisions = i32(options.cellSubdivisions);

    var particle = particlesSource[id.x];
    let myType = u32(particle.particleType);
    let myTypeOffset = myType * options.numTypes;
    let binInfo = getBinInfo(vec2f(particle.x, particle.y), options);

    var binXMin = binInfo.binId.x - cellSubdivisions;
    var binYMin = binInfo.binId.y - cellSubdivisions;
    var binXMax = binInfo.binId.x + cellSubdivisions;
    var binYMax = binInfo.binId.y + cellSubdivisions;

    if (!is_wrapping) {
        binXMin = max(0, binXMin);
        binYMin = max(0, binYMin);
        binXMax = min(binInfo.gridSize.x - 1, binXMax);
        binYMax = min(binInfo.gridSize.y - 1, binYMax);
    }

    var totalForce = vec2f(0.0, 0.0);
    let ownTemperature = thermalSource[id.x];
    var thermalFlux = vec4f(0.0);
    var thermalWeightSum = 0.0;
    var crowding = 0.0;
    var compressionHeat = 0.0;
    let particlePosition = vec2f(particle.x, particle.y);

    for (var binX = binXMin; binX <= binXMax; binX += 1) {
        for (var binY = binYMin; binY <= binYMax; binY += 1) {
            var realBinX = binX;
            var realBinY = binY;
            if (is_wrapping) {
//                realBinX = (binX + binInfo.gridSize.x) % binInfo.gridSize.x;
//                realBinY = (binY + binInfo.gridSize.y) % binInfo.gridSize.y;
                if (binX < 0) { realBinX = binX + binInfo.gridSize.x; }
                else if (binX >= binInfo.gridSize.x) { realBinX = binX - binInfo.gridSize.x; }
                if (binY < 0) { realBinY = binY + binInfo.gridSize.y; }
                else if (binY >= binInfo.gridSize.y) { realBinY = binY - binInfo.gridSize.y; }
            }
            let binIndex = u32(realBinY * binInfo.gridSize.x + realBinX);
            let binStart = binOffset[binIndex];
            let binEnd = binOffset[binIndex + 1u];

            for (var j = binStart; j < binEnd; j += 1u) {
                if (j == id.x) { continue; }

                let other = particlesSource[j];

                var r = vec2f(other.x, other.y) - particlePosition;

                if (is_wrapping) {
                    if (abs(r.x) >= half_width) { r.x -= sign(r.x) * options.simWidth; }
                    if (abs(r.y) >= half_height) { r.y -= sign(r.y) * options.simHeight; }
                }

                // Scale before squaring: direct dot(r, r) underflows for separations near 1e-35.
                let distanceScale = max(abs(r.x), abs(r.y));
                if (distanceScale == 0.0) { continue; }
                let scaledOffset = r / distanceScale;
                let dist = distanceScale * sqrt(dot(scaledOffset, scaledOffset));

                let otherType = u32(other.particleType);
                let interaction = get_interaction(myTypeOffset + otherType);
                let maxR = interaction.z;

                if (dist < maxR && maxR > 0.0) {
                    let invDist = min(1.0 / dist, 1e38);
                    let minR = interaction.y;
                    var force : f32;

                    if (dist < minR) {
//                        force = (options.repel / minR) * dist - options.repel;
//                        force = (dist * (1.0 / minR) - 1.0) * options.repel;
//                        force = (dist / minR - 1.0) * options.repel;
                        force = fma(dist / minR, repelForce, -repelForce);
                    } else {
                        let rule = interaction.x;
                        let mid = (minR + maxR) * 0.5;
                        let slope = rule / (mid - minR);
                        force = fma(-slope, abs(dist - mid), rule);
                    }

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
                            totalForce += r * (thermalPressure * invDist);
                        }
                    }
                    if (dist < minR && force < 0.0) {
                        let relativeVelocity = vec2f(other.vx - particle.vx, other.vy - particle.vy);
                        let closingSpeed = max(0.0, -dot(relativeVelocity, r * invDist));
                        compressionHeat += closingSpeed * closingSpeed * max(options.frictionFactor, 0.0);
                    }

                    let scaledForce = force * invDist;
                    totalForce.x = fma(r.x, scaledForce, totalForce.x);
                    totalForce.y = fma(r.y, scaledForce, totalForce.y);
                }
            }
        }
    }

    let forceFactor = options.forceFactor * deltaTime * 60.0;
    particle.vx = fma(totalForce.x, forceFactor, particle.vx);
    particle.vy = fma(totalForce.y, forceFactor, particle.vy);

    particlesDestination[id.x] = particle;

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
        // Pairwise heat flux is symmetric; the limiter keeps dense clusters stable.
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
    thermalDestination[id.x] = nextTemperature;
}

//@compute @workgroup_size(64)
//fn computeForces(@builtin(global_invocation_id) id : vec3u) {
//    if (id.x >= options.numParticles) { return; }
//
//    let half_width = options.simWidth * 0.5;
//    let half_height = options.simHeight * 0.5;
//    let is_wrapping = options.isWallWrap == 1u;
//
//    var particle = particlesSource[id.x];
//    let myType = u32(particle.particleType);
//    let binInfo = getBinInfo(vec2f(particle.x, particle.y), options);
//
//    var totalForce = vec2f(0.0, 0.0);
//    let particlePosition = vec2f(particle.x, particle.y);
//
//    // Boucle unifiée sur le voisinage 3x3
//    for (var dx = -1; dx <= 1; dx += 1) {
//        for (var dy = -1; dy <= 1; dy += 1) {
//            var realBinX = binInfo.binId.x + dx;
//            var realBinY = binInfo.binId.y + dy;
//
//            if (is_wrapping) {
//                if (realBinX < 0) { realBinX += binInfo.gridSize.x; }
//                else if (realBinX >= binInfo.gridSize.x) { realBinX -= binInfo.gridSize.x; }
//                if (realBinY < 0) { realBinY += binInfo.gridSize.y; }
//                else if (realBinY >= binInfo.gridSize.y) { realBinY -= binInfo.gridSize.y; }
//            } else {
//                if (realBinX < 0 || realBinX >= binInfo.gridSize.x ||
//                    realBinY < 0 || realBinY >= binInfo.gridSize.y) {
//                    continue;
//                }
//            }
//
//            let binIndex = u32(realBinY * binInfo.gridSize.x + realBinX);
//            let binStart = binOffset[binIndex];
//            let binEnd = binOffset[binIndex + 1];
//
//            for (var j = binStart; j < binEnd; j += 1) {
//                if (j == id.x) { continue; }
//
//                let other = particlesSource[j];
//                let otherType = u32(other.particleType);
//
//                let interactionIndex = myType * options.numTypes + otherType;
//                let interaction = get_interaction(interactionIndex);
//
//                var r = vec2f(other.x, other.y) - particlePosition;
//
//                if (is_wrapping) {
//                    if (abs(r.x) >= half_width) { r.x -= sign(r.x) * options.simWidth; }
//                    if (abs(r.y) >= half_height) { r.y -= sign(r.y) * options.simHeight; }
//                }
//
//                let maxR = interaction.z;
//                let distSquared = dot(r, r);
//
//                if (distSquared > 0.0001 && distSquared < maxR * maxR) {
//                    let dist = sqrt(distSquared);
//                    let minR = interaction.y;
//                    var force = 0.0;
//
//                    if (dist < minR) {
//                        force = (dist * (1.0 / minR) - 1.0) * options.repel;
//                    } else {
//                        let rule = interaction.x;
//                        let mid = (minR + maxR) * 0.5;
//                        if (mid > minR) { // Évite la division par zéro
//                            let invSlopeDenom = 1.0 / (mid - minR);
//                            let slope = rule * invSlopeDenom;
//                            force = -(slope * abs(dist - mid)) + rule;
//                        }
//                    }
//                    if (force != 0.0) {
//                        let invDist = 1.0 / dist;
//                        let scaledForce = force * invDist;
//                        totalForce.x += r.x * scaledForce;
//                        totalForce.y += r.y * scaledForce;
//                    }
//                }
//            }
//        }
//    }
//
//    particle.vx += totalForce.x * options.forceFactor;
//    particle.vy += totalForce.y * options.forceFactor;
//
//    particlesDestination[id.x] = particle;
//}
