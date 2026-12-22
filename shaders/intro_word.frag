#version 460 core

// « KINOS » en verre : des bords taillés qui prennent la lumière du faisceau
// (à gauche), et les couleurs des films qui traversent les lettres. Rien ne se
// voit avant que la lumière n'y arrive, pas même la lueur.

#include <flutter/runtime_effect.glsl>

uniform vec4 uMaskBox;   // gauche, haut, largeur, hauteur
uniform vec4 uBevelBox;
uniform vec4 uWideBox;
uniform vec2 uWord;      // gauche et longueur du mot
uniform float uTop;
uniform float uHeight;
uniform float uLit;      // 0 à 1 : la lumière traverse le mot
uniform float uFlash;
uniform float uShine;    // abscisse du reflet
uniform float uGlint;    // sa force
uniform float uLean;
uniform float uTime;
uniform float uFilmed;
uniform vec3 uGlow;
uniform sampler2D uMask;
uniform sampler2D uBevel;
uniform sampler2D uWide;
uniform sampler2D uFilms;

out vec4 fragColor;

vec3 film(float x) {
  float w = abs(fract(x) * 2.0 - 1.0);
  return mix(uGlow, texture(uFilms, vec2(0.02 + 0.96 * w, 0.5)).rgb, uFilmed);
}

float inside(vec2 uv) {
  vec2 s = step(vec2(0.0), uv) * step(uv, vec2(1.0));
  return s.x * s.y;
}

float bevel(vec2 p) {
  vec2 uv = (p - uBevelBox.xy) / uBevelBox.zw;
  return texture(uBevel, clamp(uv, 0.0, 1.0)).a;
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 maskUv = (p - uMaskBox.xy) / uMaskBox.zw;
  float m = texture(uMask, clamp(maskUv, 0.0, 1.0)).a * inside(maskUv);
  float wide = texture(uWide, clamp((p - uWideBox.xy) / uWideBox.zw, 0.0, 1.0)).a;

  // La lumière avance, penchée comme le faisceau.
  float y = (p.y - uTop) / uHeight;
  float along = (p.x - uWord.x - uLean * (p.y - uTop - uHeight * 0.5)) / uWord.y;
  float front = uLit * 1.5 - 0.15;
  float lit = 1.0 - smoothstep(front - 0.22, front, along);
  float crest = exp(-pow((along - front + 0.12) / 0.09, 2.0)) *
                (1.0 - smoothstep(0.85, 1.0, uLit));

  // La taille du verre.
  float e = uHeight * 0.012;
  float h = bevel(p);
  vec2 slope = vec2(bevel(p - vec2(e, 0.0)) - bevel(p + vec2(e, 0.0)),
                    bevel(p - vec2(0.0, e)) - bevel(p + vec2(0.0, e)));
  vec2 n = slope * 2.1;
  float steep = clamp(length(n), 0.0, 1.0);
  float facing = dot(n, normalize(vec2(-0.86, -0.5)));

  // À travers le verre : les couleurs des films, déviées par les bords.
  float across = (p.x + uLean * p.y + n.x * uHeight * 0.55) / uWord.y;
  float down = y + n.y * 0.6;
  vec3 through = film(across * 0.34 + down * 0.10 - uTime * 0.075);
  vec3 second = film(across * 0.22 - down * 0.12 + 0.30 + uTime * 0.05);
  float wave = 0.5 + 0.5 * sin(across * 5.0 + down * 2.0 - uTime * 0.9);
  vec3 body = mix(through, second, wave * 0.55);
  // Clair en haut, profond en bas ; toujours assez clair pour se lire.
  body = mix(body, vec3(1.0), 0.90 - 0.62 * smoothstep(0.10, 1.05, down));
  body *= 0.86 + 0.14 * wave;

  // Les bords : blancs face au faisceau, dans la couleur d'en face derrière.
  vec3 rim = vec3(1.0) * pow(max(facing, 0.0), 1.4) * 1.25 +
             second * pow(max(-facing, 0.0), 1.2) * 0.45;
  body = body * (1.0 - 0.50 * steep) + rim;

  // Le reflet : il éclaire, sans jamais assombrir.
  float s = (p.x - uShine + uLean * -(p.y - uTop - uHeight * 0.5)) / uHeight;
  float streak = exp(-pow(s / 0.20, 2.0)) + 0.35 * exp(-pow((s + 0.42) / 0.07, 2.0));
  body += (vec3(0.6) + rim * 0.5) * streak * uGlint;
  body += vec3(1.0) * (crest * 0.9 + uFlash * 0.35 * lit);

  vec3 around = film(along * 0.5 - uTime * 0.05) *
                (wide * wide * 0.7 + wide * 0.22) *
                (0.75 + uFlash * 0.7 + uGlint * exp(-s * s * 1.5) * 0.7);

  vec3 color = mix(around, clamp(body, 0.0, 1.0), m) * lit;
  // Là où la lumière n'arrive qu'à peine, elle a la couleur du film, pas du
  // gris.
  vec3 warm = through / max(max(through.r, max(through.g, through.b)), 0.001);
  color *= mix(warm, vec3(1.0), lit);
  color = clamp(color, 0.0, 1.0);
  float alpha = mix(max(color.r, max(color.g, color.b)), lit, m);
  fragColor = vec4(min(color, vec3(alpha)), alpha);
}
