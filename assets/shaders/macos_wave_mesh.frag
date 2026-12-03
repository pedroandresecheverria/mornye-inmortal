#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform vec4 uColor1;
uniform vec4 uColor2;
uniform vec4 uColor3;
uniform vec4 uColor4;

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = uSize.x / max(uSize.y, 1.0);
  vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5);

  float t = uTime * 0.65;

  // Ondas cruzadas rapidas de alta definicion estilo macOS Apple Music
  float w1 = sin(p.x * 2.4 + t * 1.15 + cos(p.y * 2.1 - t * 0.85) * 1.35);
  float w2 = cos(p.y * 2.6 - t * 1.05 + sin(p.x * 1.9 + t * 0.95) * 1.35);
  float w3 = sin((p.x - p.y) * 2.2 + t * 1.25 + w1 * 0.85);
  float w4 = cos((p.x + p.y) * 2.0 - t * 0.90 + w2 * 0.85);

  float m1 = smoothstep(-1.1, 1.1, w1 * 0.6 + w3 * 0.4);
  float m2 = smoothstep(-1.1, 1.1, w2 * 0.6 + w4 * 0.4);
  float m3 = smoothstep(-0.9, 1.0, sin(w1 + w2 - t * 0.5));

  vec3 topMix = mix(uColor1.rgb, uColor2.rgb, m1);
  vec3 botMix = mix(uColor3.rgb, uColor4.rgb, m2);
  vec3 col = mix(topMix, botMix, smoothstep(0.08, 0.92, uv.y + w3 * 0.14));
  col = mix(col, uColor4.rgb, m3 * 0.42);
  float darkPocket = smoothstep(0.15, 0.95, sin(p.x * 1.6 - p.y * 1.4 + t * 0.7));
  col *= mix(0.42, 1.08, darkPocket);

  // Vineteado sutil para contraste cristalino en el centro
  float dist = length(p * vec2(0.85, 1.05));
  col *= mix(1.04, 0.76, smoothstep(0.25, 1.15, dist));

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
