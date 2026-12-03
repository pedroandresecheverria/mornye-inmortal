#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform sampler2D uTex;

out vec4 fragColor;

vec2 sampleLayer(vec2 uv, vec2 offset, float angle, float scale) {
  vec2 p = (uv - 0.5 - offset) / scale;
  float s = sin(angle);
  float c = cos(angle);
  return vec2(p.x * c - p.y * s, p.x * s + p.y * c) + 0.5;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = uSize.x / max(uSize.y, 1.0);
  vec2 p = vec2((uv.x - 0.5) * aspect + 0.5, uv.y);

  // Velocidades exactas de las 4 capas de Apple Music (38s, 26s, 31s, 19s)
  float a1 = uTime * (6.28318 / 38.0);
  float a2 = -uTime * (6.28318 / 26.0) + 1.05;
  float a3 = uTime * (6.28318 / 31.0) + 2.10;
  float a4 = -uTime * (6.28318 / 19.0) + 3.40;

  // Cuadricula 2x2 superpuesta a distintas escalas (1.80x, 1.35x, 1.45x, 0.95x)
  vec3 l1 = texture(uTex, clamp(sampleLayer(p, vec2(0.0, 0.0), a1, 1.80), 0.02, 0.98)).rgb;
  vec3 l2 = texture(uTex, clamp(sampleLayer(p, vec2(-0.24, -0.22), a2, 1.35), 0.02, 0.98)).rgb;
  vec3 l3 = texture(uTex, clamp(sampleLayer(p, vec2(0.26, 0.20), a3, 1.45), 0.02, 0.98)).rgb;
  vec3 l4 = texture(uTex, clamp(sampleLayer(p, vec2(0.04, -0.05), a4, 0.95), 0.02, 0.98)).rgb;

  vec3 col = mix(l1, l2, 0.45);
  col = mix(col, l3, 0.40);
  // Mezcla luminosa suave del nucleo central (0.95x)
  col = 1.0 - (1.0 - col) * (1.0 - l4 * 0.42);

  // Vineteado sutil de Apple Music
  float dist = length((uv - 0.5) * vec2(1.05, 1.0));
  col *= mix(1.02, 0.68, smoothstep(0.22, 0.98, dist));

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
