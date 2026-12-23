#version 460 core

// « KINOS » en verre fin : des bords taillés qui prennent la lumière du faisceau
// (à gauche), les couleurs des films dans les lettres, et ce qui les traverse
// part en rayons derrière elles. Rien ne se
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
  // Verre fin : on voit au travers. La lumière du faisceau y entre par la
  // gauche et s'y promène.
  float near = exp(-along * 1.6);
  float drift = 0.5 + 0.5 * sin(across * 9.0 - down * 5.0 - uTime * 1.5);
  float caustic = pow(1.0 - abs(sin(across * 13.0 + down * 4.0 + wave * 2.2 - uTime * 1.1)), 5.0);
  float top = 1.0 - smoothstep(0.0, 1.0, down);
  body *= 0.18 + 0.17 * top + 0.24 * near + 0.09 * drift;
  body += mix(through, vec3(1.0), 0.25) * caustic * (0.15 + 0.21 * near);

  // Les bords portent la lumière ; un éclat les parcourt sans cesse.
  float line = exp(-pow((h - 0.56) / 0.13, 2.0));
  float run = pow(0.5 + 0.5 * cos(6.2832 * (along * 1.1 + y * 0.35 - uTime * 0.42)), 10.0);
  vec3 rim = vec3(1.0) * pow(max(facing, 0.0), 1.3) * 1.2 +
             second * pow(max(-facing, 0.0), 1.1) * 0.95 +
             mix(second, vec3(1.0), 0.35) * line * 0.40 +
             vec3(1.0) * (line + steep * 0.5) * run * 0.85;
  body += rim;

  // Le reflet : il éclaire, sans jamais assombrir.
  float s = (p.x - uShine + uLean * -(p.y - uTop - uHeight * 0.5)) / uHeight;
  float streak = exp(-pow(s / 0.20, 2.0)) + 0.35 * exp(-pow((s + 0.42) / 0.07, 2.0));
  body += (mix(through, vec3(1.0), 0.5) * 0.55 + rim * 0.5) * streak * uGlint;
  body += vec3(1.0) * crest * 0.9 + mix(through, vec3(1.0), 0.4) * uFlash * 0.35 * lit;

  // Les rayons : la lumière du faisceau, passée par les lettres.
  vec2 lamp = vec2(uWord.x - uHeight * 0.5, uTop + uHeight * 0.5);
  vec2 away = p - lamp;
  float shaft = 0.0;
  float grain = fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
  for (float i = 0.0; i < 28.0; i += 1.0) {
    float k = (i + grain) / 28.0;
    vec2 at = (lamp + away * (1.0 - 0.52 * k) - uMaskBox.xy) / uMaskBox.zw;
    shaft += texture(uMask, clamp(at, 0.0, 1.0)).a * inside(at) * (1.0 - k);
  }
  shaft *= 0.0714;
  // Éteints avant le bord de leur zone.
  // [_rays] dans update_intro_painter.dart.
  vec2 edge = (p - uWideBox.xy + vec2(0.0, uHeight * 0.6)) /
              (uWideBox.zw + vec2(uHeight * 1.6, uHeight * 1.2));
  edge = smoothstep(vec2(0.0), vec2(0.12, 0.3), edge) * smoothstep(vec2(0.0), vec2(0.3), 1.0 - edge);
  shaft *= edge.x * edge.y;

  vec3 around = film(along * 0.5 - uTime * 0.05) *
                (wide * wide * 0.7 + wide * 0.22) *
                (0.95 + uFlash * 0.9 + uGlint * exp(-s * s * 1.5) * 0.7);
  around += film(along * 0.4 + y * 0.12 - uTime * 0.05) * shaft *
            (0.62 + 0.9 * uFlash + 0.6 * uGlint * exp(-s * s * 0.4));

  vec3 color = mix(around, clamp(body + around * 0.12, 0.0, 1.0), m) * lit;
  // Là où la lumière n'arrive qu'à peine, elle a la couleur du film, pas du
  // gris.
  vec3 warm = through / max(max(through.r, max(through.g, through.b)), 0.001);
  color *= mix(warm, vec3(1.0), lit);
  color = clamp(color, 0.0, 1.0);
  float alpha = max(color.r, max(color.g, color.b));
  fragColor = vec4(min(color, vec3(alpha)), alpha);
}
