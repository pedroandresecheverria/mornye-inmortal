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

  // Deformacion liquida suave de dominio (nubes de seda estilo Apple Music iOS/Android)
  vec2 q = p;
  q.x += 0.14 * sin(p.y * 2.4 + uPhase * 1.1) + 0.08 * cos(p.x * 2.0 - uPhase * 0.8);
  q.y += 0.14 * cos(p.x * 2.3 - uPhase * 0.95) + 0.08 * sin(p.y * 2.1 + uPhase * 0.75);

  // 4 nodos de color flotando en orbitas de Lissajous suaves
  vec2 n1 = vec2(sin(uPhase * 0.85) * 0.34, cos(uPhase * 0.65) * 0.36 - 0.12);
  vec2 n2 = vec2(cos(uPhase * 0.72 + 1.4) * 0.36, sin(uPhase * 0.90 + 0.8) * 0.34 + 0.10);
  vec2 n3 = vec2(sin(uPhase * 0.62 + 2.8) * 0.32, -cos(uPhase * 0.78 + 2.1) * 0.38);
  vec2 n4 = vec2(-cos(uPhase * 0.95 + 3.9) * 0.30, sin(uPhase * 0.58 + 1.7) * 0.32 + 0.14);

  // Pesos gaussianos anchos para fusion sin bordes ni formas de foto
  float w1 = exp(-dot(q - n1, q - n1) * 2.55) + 0.12;
  float w2 = exp(-dot(q - n2, q - n2) * 2.45) + 0.12;
  float w3 = exp(-dot(q - n3, q - n3) * 2.65) + 0.12;
  float w4 = exp(-dot(q - n4, q - n4) * 2.50) + 0.12;

  float wSum = w1 + w2 + w3 + w4;
  vec3 col = (uC1.rgb * w1 + uC2.rgb * w2 + uC3.rgb * w3 + uC4.rgb * w4) / wSum;

  // Vineteado suave para profundidad cinematografica
  float v = length(p * vec2(0.95, 1.05));
  col *= mix(1.06, 0.72, smoothstep(0.18, 0.96, v));

  fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
