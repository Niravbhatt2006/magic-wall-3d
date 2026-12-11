#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform vec2 uTilt;          // Smoothed IMU tilt (-1.0 .. 1.0)
uniform float uTime;         // Continuous time for atmospheric drift
uniform float uAmbientLux;   // Normalized ambient light (0.0 dark .. 1.0 bright)
uniform float uParallaxAmt;  // 0.0 .. 1.0
uniform float uRelightAmt;   // 0.0 .. 1.0
uniform float uFogAmt;       // 0.0 .. 1.0
uniform vec2 uTouchPos;      // Normalized touch / S-Pen ripple origin (0..1)
uniform float uTouchRipple;  // Ripple intensity (0.0 .. 1.0)
uniform vec3 uAccentColor;   // HCT-locked harmony color (0..1 RGB)
uniform sampler2D uColorTex;
uniform sampler2D uDepthTex; // 0.0 = far background, 1.0 = closest subject

out vec4 fragColor;

vec3 computeNormal(vec2 uv, vec2 texel) {
    float dL = texture(uDepthTex, clamp(uv - vec2(texel.x * 2.0, 0.0), 0.002, 0.998)).r;
    float dR = texture(uDepthTex, clamp(uv + vec2(texel.x * 2.0, 0.0), 0.002, 0.998)).r;
    float dD = texture(uDepthTex, clamp(uv - vec2(0.0, texel.y * 2.0), 0.002, 0.998)).r;
    float dU = texture(uDepthTex, clamp(uv + vec2(0.0, texel.y * 2.0), 0.002, 0.998)).r;
    return normalize(vec3((dL - dR) * 3.4, (dD - dU) * 3.4, 1.0));
}

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution;
    vec2 texel = 1.0 / uResolution;

    // 1. Touch / S-Pen Refractive Wave Displacement
    vec2 rippleOffset = vec2(0.0);
    if (uTouchRipple > 0.005) {
        vec2 delta = uv - uTouchPos;
        float dist = length(delta * vec2(uResolution.x / uResolution.y, 1.0));
        float wave = sin(dist * 34.0 - uTime * 9.0) * exp(-dist * 5.0) * uTouchRipple;
        rippleOffset = normalize(delta + vec2(0.0001)) * wave * 0.014;
    }

    // 2. 8-Step Continuous Parallax Occlusion Mapping (True 2.5D Volume)
    vec2 parallaxDir = uTilt * (0.036 * uParallaxAmt);
    vec2 curUV = uv + rippleOffset;
    float layerDepth = 1.0;
    const float stepSize = 0.125; // 1.0 / 8.0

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

    // Subtle chromatic dispersion on touch wave crest
    if (uTouchRipple > 0.02) {
        float rCh = texture(uColorTex, clamp(finalUV + rippleOffset * 0.6, 0.002, 0.998)).r;
        float bCh = texture(uColorTex, clamp(finalUV - rippleOffset * 0.6, 0.002, 0.998)).b;
        albedo = mix(albedo, vec3(rCh, albedo.g, bCh), uTouchRipple * 0.65);
    }

    // 3. Real-Time 3D Studio Normal Relighting (Virtual Key Light + Ambient Lux)
    vec3 relight = vec3(0.0);
    if (uRelightAmt > 0.01) {
        vec3 normal = computeNormal(finalUV, texel);
        vec3 lightDir = normalize(vec3(uTilt.x * 1.8, -uTilt.y * 1.8, 0.85));
        vec3 viewDir = vec3(0.0, 0.0, 1.0);
        vec3 halfVec = normalize(lightDir + viewDir);

        float spec = pow(max(dot(normal, halfVec), 0.0), 26.0) * smoothstep(0.38, 0.86, depth);
        float fresnel = pow(1.0 - max(dot(normal, viewDir), 0.0), 2.8) * smoothstep(0.42, 0.92, depth);

        // Adaptive room lighting: stronger luminous rim in dark rooms, crisp sheen in daylight
        float luxAdapt = mix(1.38, 0.58, clamp(uAmbientLux, 0.0, 1.0));
        relight = uAccentColor * (spec * 0.45 + fresnel * 0.34) * uRelightAmt * luxAdapt;
    }

    // 4. Depth-Tested Volumetric Atmospheric Mist (stays strictly behind foreground subject)
    vec3 atmosphere = vec3(0.0);
    if (uFogAmt > 0.01) {
        float bgMask = 1.0 - smoothstep(0.44, 0.64, depth);
        float w1 = sin(finalUV.x * 4.8 + uTime * 0.45) * cos(finalUV.y * 3.4 - uTime * 0.28);
        float w2 = cos((finalUV.x + finalUV.y) * 6.5 - uTime * 0.35);
        float mist = clamp(0.5 + 0.3 * w1 + 0.2 * w2, 0.0, 1.0);
        atmosphere = uAccentColor * (0.14 * mist * uFogAmt) * bgMask;
    }

    vec3 finalRgb = albedo + relight + atmosphere;
    fragColor = vec4(clamp(finalRgb, 0.0, 1.0), 1.0);
}
