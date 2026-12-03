#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uPhase;
uniform vec4 uC1;
uniform vec4 uC2;
uniform vec4 uC3;
uniform vec4 uC4;

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float aspect = uSize.x / max(uSize.y, 1.0);
  vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5);

  // Ondulacion organica amplia estilo Apple Music
  vec2 q = p;
  q.x += 0.18 * sin(p.y * 2.6 + uPhase * 0.95) + 0.09 * cos(p.x * 2.2 - uPhase * 0.75);
  q.y += 0.18 * cos(p.x * 2.4 - uPhase * 0.85) + 0.09 * sin(p.y * 2.3 + uPhase * 0.70);

  // 4 centros bien separados en las 4 zonas de la pantalla
  vec2 n1 = vec2(-0.24 + sin(uPhase * 0.80) * 0.28, -0.26 + cos(uPhase * 0.65) * 0.22);
  vec2 n2 = vec2( 0.26 + cos(uPhase * 0.72 + 1.2) * 0.26, -0.18 + sin(uPhase * 0.88) * 0.26);
  vec2 n3 = vec2(-0.20 + sin(uPhase * 0.64 + 2.5) * 0.28,  0.28 - cos(uPhase * 0.78) * 0.24);
  vec2 n4 = vec2( 0.22 - cos(uPhase * 0.90 + 3.6) * 0.26,  0.24 + sin(uPhase * 0.60) * 0.26);

  // Caida pronunciada (5.8) SIN base comun para que rojo + verde NUNCA se mezclen en oliva!
  float w1 = exp(-dot(q - n1, q - n1) * 5.8) + 0.002;
  float w2 = exp(-dot(q - n2, q - n2) * 5.6) + 0.002;
  float w3 = exp(-dot(q - n3, q - n3) * 5.8) + 0.002;
  float w4 = exp(-dot(q - n4, q - n4) * 5.5) + 0.002;

  float wSum = w1 + w2 + w3 + w4;
  vec3 col = (uC1.rgb * w1 + uC2.rgb * w2 + uC3.rgb * w3 + uC4.rgb * w4) / wSum;

  // Bolsas de sombra profunda estilo Apple Music para contraste rico
  float pocket = smoothstep(-0.6, 0.8, sin(q.x * 2.2 - q.y * 1.9 + uPhase * 0.5));
  col *= mix(0.62, 1.12, pocket);

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
