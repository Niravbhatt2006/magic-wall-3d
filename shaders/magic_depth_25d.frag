#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform vec2 uImageSize;     // Natural upright pixel size of background image
uniform vec2 uTilt;          // Smoothed IMU tilt (-1.0 .. 1.0)
uniform float uTime;         // Continuous time
uniform float uAmbientLux;   // Normalized ambient light (0.0 .. 1.0)
uniform float uParallaxAmt;  // 0.0 .. 1.0
uniform float uRelightAmt;   // 0.0 .. 1.0
uniform float uFogAmt;       // 0.0 .. 1.0
uniform vec2 uTouchPos;      // Normalized touch origin (0..1)
uniform float uTouchRipple;  // Ripple intensity (0.0 .. 1.0)
uniform vec3 uAccentColor;   // HCT harmony color (0..1 RGB)
uniform float uBgZoom;       // User background zoom (0.8 .. 2.5)
uniform vec2 uBgPan;         // User background pan (-0.5 .. 0.5)
uniform sampler2D uColorTex;
uniform sampler2D uDepthTex;

out vec4 fragColor;

// Maps screen UV (0..1) cleanly into image UV (0..1) using exact BoxFit.cover + Zoom + Pan
vec2 toCoverUV(vec2 screenUV) {
    float viewAspect = uResolution.x / max(uResolution.y, 1.0);
    float imgAspect = uImageSize.x / max(uImageSize.y, 1.0);

    vec2 scale = vec2(1.0);
    if (imgAspect > viewAspect) {
        scale.x = viewAspect / imgAspect;
    } else {
        scale.y = imgAspect / viewAspect;
    }

    vec2 centered = (screenUV - vec2(0.5)) * scale / max(uBgZoom, 0.5);
    return centered + vec2(0.5) - uBgPan * scale;
}

vec3 computeNormal(vec2 uv, vec2 texel) {
    float dL = texture(uDepthTex, clamp(uv - vec2(texel.x * 2.0, 0.0), 0.002, 0.998)).r;
    float dR = texture(uDepthTex, clamp(uv + vec2(texel.x * 2.0, 0.0), 0.002, 0.998)).r;
    float dD = texture(uDepthTex, clamp(uv - vec2(0.0, texel.y * 2.0), 0.002, 0.998)).r;
    float dU = texture(uDepthTex, clamp(uv + vec2(0.0, texel.y * 2.0), 0.002, 0.998)).r;
    return normalize(vec3((dL - dR) * 3.2, (dD - dU) * 3.2, 1.0));
}

void main() {
    vec2 screenUV = FlutterFragCoord().xy / max(uResolution, vec2(1.0));
    vec2 uv = toCoverUV(screenUV);
    vec2 texel = 1.0 / max(uImageSize, vec2(1.0));

    // 1. Touch / S-Pen Refractive Wave
    vec2 rippleOffset = vec2(0.0);
    if (uTouchRipple > 0.005) {
        vec2 delta = screenUV - uTouchPos;
        float dist = length(delta * vec2(uResolution.x / max(uResolution.y, 1.0), 1.0));
        float wave = sin(dist * 34.0 - uTime * 9.0) * exp(-dist * 5.0) * uTouchRipple;
        rippleOffset = normalize(delta + vec2(0.0001)) * wave * 0.012;
    }

    // 2. 8-Step Continuous Parallax Occlusion Mapping
    vec2 parallaxDir = uTilt * (0.028 * uParallaxAmt);
    vec2 curUV = uv + rippleOffset;
    float layerDepth = 1.0;
    const float stepSize = 0.125;

    for (int i = 0; i < 8; i++) {
        float sampledDepth = texture(uDepthTex, clamp(curUV, 0.002, 0.998)).r;
        if (sampledDepth >= layerDepth) {
            break;
        }
        curUV -= parallaxDir * stepSize;
        layerDepth -= stepSize;
    }

    vec2 finalUV = clamp(curUV, 0.002, 0.998);
    vec3 albedo = texture(uColorTex, finalUV).rgb;
    float depth = texture(uDepthTex, finalUV).r;

    if (uTouchRipple > 0.02) {
        float rCh = texture(uColorTex, clamp(finalUV + rippleOffset * 0.55, 0.002, 0.998)).r;
        float bCh = texture(uColorTex, clamp(finalUV - rippleOffset * 0.55, 0.002, 0.998)).b;
        albedo = mix(albedo, vec3(rCh, albedo.g, bCh), uTouchRipple * 0.6);
    }

    // 3. Real-Time 3D Normal-Map Relighting
    vec3 relight = vec3(0.0);
    if (uRelightAmt > 0.01) {
        vec3 normal = computeNormal(finalUV, texel);
        vec3 lightDir = normalize(vec3(uTilt.x * 1.8, -uTilt.y * 1.8, 0.85));
        vec3 viewDir = vec3(0.0, 0.0, 1.0);
        vec3 halfVec = normalize(lightDir + viewDir);

        float spec = pow(max(dot(normal, halfVec), 0.0), 26.0) * smoothstep(0.38, 0.86, depth);
        float fresnel = pow(1.0 - max(dot(normal, viewDir), 0.0), 2.8) * smoothstep(0.42, 0.92, depth);
        float luxAdapt = mix(1.35, 0.55, clamp(uAmbientLux, 0.0, 1.0));
        relight = uAccentColor * (spec * 0.42 + fresnel * 0.30) * uRelightAmt * luxAdapt;
    }

    // 4. Depth-Tested Volumetric Mist (strictly behind foreground)
    vec3 atmosphere = vec3(0.0);
    if (uFogAmt > 0.01) {
        float bgMask = 1.0 - smoothstep(0.44, 0.64, depth);
        float w1 = sin(screenUV.x * 4.8 + uTime * 0.45) * cos(screenUV.y * 3.4 - uTime * 0.28);
        float w2 = cos((screenUV.x + screenUV.y) * 6.5 - uTime * 0.35);
        float mist = clamp(0.5 + 0.3 * w1 + 0.2 * w2, 0.0, 1.0);
        atmosphere = uAccentColor * (0.14 * mist * uFogAmt) * bgMask;
    }

    fragColor = vec4(clamp(albedo + relight + atmosphere, 0.0, 1.0), 1.0);
}
