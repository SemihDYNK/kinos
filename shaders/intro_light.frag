#version 460 core

// Le faisceau de l'intro 1.0 et l'air qu'il éclaire : un cœur blanc, les
// couleurs des films enroulées autour, une brume qui les prend. Dessiné en
// lumière ajoutée ; il s'éteint de lui-même, sans bord.

#include <flutter/runtime_effect.glsl>

uniform vec2 uMiddle;   // l'axe à mi-hauteur
uniform float uLean;
uniform float uWidth;   // demi-largeur du cœur
uniform float uPower;   // le faisceau
uniform float uAir;     // la brume
uniform float uTip;     // où il s'arrête, vers le bas
uniform float uBurst;   // l'éclat à sa pointe
uniform float uTime;
uniform float uFilmed;  // part des couleurs des films (0 : la lueur seule)
uniform vec3 uGlow;
uniform sampler2D uFilms;

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(0.1031, 0.1030));
  p += dot(p, p.yx + 33.33);
  return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
             f.y);
}

// Aller-retour dans la bande des couleurs : jamais de raccord visible.
vec3 film(float x) {
  float w = abs(fract(x) * 2.0 - 1.0);
  return mix(uGlow, texture(uFilms, vec2(0.02 + 0.96 * w, 0.5)).rgb, uFilmed);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float x = p.x - uMiddle.x - uLean * (p.y - uMiddle.y);
  float a = abs(x);
  float u = x / uWidth;
  float run = 1.0 - smoothstep(uTip - 30.0, uTip + 130.0, p.y);
  vec3 color = vec3(0.0);

  if (uPower > 0.0) {
    vec3 beam = vec3(1.0) * exp(-u * u * 0.75) * 1.5;
    // Les couleurs des films, en brins qui tournent autour du cœur.
    // Serrés et fins : une corde de lumière, pas un ruban.
    for (int i = 0; i < 7; i++) {
      float k = float(i);
      float turn = p.y * (0.0125 + 0.0013 * k) - uTime * (2.1 + 0.17 * k) +
                   k * 2.4;
      float d = (u - sin(turn) * (0.55 + 0.11 * k)) / 0.34;
      beam += film(k * 0.14 + p.y * 0.0002 - uTime * 0.04) * exp(-d * d) *
              (0.34 + 0.20 * cos(turn));
    }
    float halo = 1.0 / (1.0 + pow(a / (uWidth * 4.2), 2.0));
    beam += film(0.12 + p.y * 0.0004 - uTime * 0.04) * halo * halo * 0.5;
    color += beam * uPower * run;
  }

  // La brume : elle dérive lentement, plus dense près de la lumière.
  vec2 drift = vec2(p.x * 0.0021 - uTime * 0.05, p.y * 0.0030 + uTime * 0.09);
  float mist = noise(drift) * 0.65 + noise(drift * 2.7 + 7.0) * 0.35;
  mist = smoothstep(0.12, 0.95, mist);
  color += film(0.12 + p.y * 0.0004 - uTime * 0.04) *
           exp(-a / 250.0) * (0.25 + 0.75 * mist) * uAir * mix(0.55, 1.0, run);

  // La pointe, là où les lignes se rejoignent.
  if (uBurst > 0.0) {
    float d = length(vec2(x, p.y - uTip));
    color += (vec3(1.0) * exp(-d / 26.0) + film(0.12 + uTip * 0.0004 - uTime * 0.04) *
              (exp(-d / 95.0) * 0.55 + exp(-d / 300.0) * 0.16)) * uBurst;
  }

  // Au-delà du blanc, la couleur reste.
  color = 1.0 - exp(-color * 1.35);
  color += (hash(p + fract(uTime) * 61.0) - 0.5) / 255.0;
  color = clamp(color, 0.0, 1.0);
  fragColor = vec4(color, max(color.r, max(color.g, color.b)));
}
