#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform sampler2D uTex;

out vec4 fragColor;

vec2 twist(vec2 uv, vec2 center, float radius, float angle) {
  vec2 d = uv - center;
  float dist = length(d);
  if (dist < radius) {
    float pct = 1.0 - (dist / radius);
    float theta = pct * pct * angle;
    float s = sin(theta);
    float c = cos(theta);
    d = vec2(d.x * c - d.y * s, d.x * s + d.y * c);
  }
  return center + d;
}

vec2 rot(vec2 uv, float a, float scale) {
  vec2 p = (uv - 0.5) / scale;
  float s = sin(a);
  float c = cos(a);
  return vec2(p.x * c - p.y * s, p.x * s + p.y * c) + 0.5;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = uSize.x / max(uSize.y, 1.0);
  vec2 p = vec2((uv.x - 0.5) * aspect + 0.5, uv.y);

  float t = uTime * 0.28;

  // Torsiones en espiral (brazos de galaxia estilo Apple Music!)
  vec2 g1 = twist(p, vec2(0.5 + sin(t * 0.7) * 0.18, 0.5 + cos(t * 0.6) * 0.14), 1.35, 3.4);
  vec2 g2 = twist(g1, vec2(0.5 - cos(t * 0.5) * 0.22, 0.5 + sin(t * 0.8) * 0.18), 1.15, -2.8);

  // 4 capas escaladas (125%, 85%, 55%, 35%) girando en contra-rotacion
  vec3 c1 = texture(uTex, clamp(rot(g2, t * 0.55, 1.35), 0.02, 0.98)).rgb;
  vec3 c2 = texture(uTex, clamp(rot(g2, -t * 0.75 + 1.2, 0.95), 0.02, 0.98)).rgb;
  vec3 c3 = texture(uTex, clamp(rot(g1, t * 0.95 + 2.4, 0.68), 0.02, 0.98)).rgb;
  vec3 c4 = texture(uTex, clamp(rot(g2, -t * 0.45 + 3.8, 0.48), 0.02, 0.98)).rgb;

  vec3 col = mix(c1, c2, 0.48);
  col = mix(col, c3, 0.34);
  col = mix(col, c4, 0.24);

  // Vineteado profundo para contraste cristalino
  float dist = length((uv - 0.5) * vec2(1.1, 1.0));
  col *= mix(1.06, 0.58, smoothstep(0.18, 0.92, dist));

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
