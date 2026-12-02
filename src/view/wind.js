// Modyfikacje shaderów wspólne dla całej wsi:
//  - wiatr: kołysanie drzew, krzaków i trawy (wierzchołki wyżej bujają się mocniej),
//  - pory roku: odcień liści i trawy (wiosna/lato/jesień/zima) oraz śnieg na
//    powierzchniach skierowanych w górę (dachy, ziemia, korony drzew).
// Każdy materiał opisuje, czego potrzebuje, w material.userData.patch, a refreshPatch()
// składa z tego jeden onBeforeCompile.
import * as THREE from 'three';

export const windUniforms = {
  uTime: { value: 0 },
  uWindStrength: { value: 1 },
};

export const seasonUniforms = {
  uSnow: { value: 0 },
  uFoliageTint: { value: new THREE.Color(1, 1, 1) },
  uAutumnRust: { value: 0 },
  uGroundTint: { value: new THREE.Color(1, 1, 1) },
  uSnowColor: { value: new THREE.Color(0xf4f7fb) },
  uViewUp: { value: new THREE.Vector3(0, 1, 0) },
};

/**
 * @param patch.wind    { amount, maxHeight } – kołysanie
 * @param patch.foliage 0..1 – na ile materiał przyjmuje odcień liści (1 = liście, 0.3 = sosna)
 * @param patch.ground  true – odcień trawy na ziemi
 * @param patch.snow    0..1 – ile śniegu osiada na poziomych powierzchniach
 */
export function patchMaterial(material, patch) {
  material.userData.patch = { ...(material.userData.patch ?? {}), ...patch };
  refreshPatch(material);
  return material;
}

function refreshPatch(material) {
  const p = material.userData.patch;
  material.onBeforeCompile = (shader) => {
    Object.assign(shader.uniforms, windUniforms, seasonUniforms);
    shader.vertexShader = shader.vertexShader.replace(
      '#include <common>',
      `#include <common>
      uniform float uTime;
      uniform float uWindStrength;`,
    );
    if (p.wind) {
      const amt = p.wind.amount.toFixed(4);
      const mh = p.wind.maxHeight.toFixed(2);
      shader.vertexShader = shader.vertexShader.replace(
        '#include <begin_vertex>',
        `#include <begin_vertex>
        {
          vec3 basePos = vec3(0.0);
          #ifdef USE_INSTANCING
            basePos = instanceMatrix[3].xyz;
          #endif
          basePos += modelMatrix[3].xyz;
          float h = clamp(position.y / ${mh}, 0.0, 1.0);
          float phase = basePos.x * 0.21 + basePos.z * 0.17;
          float sway = sin(uTime * 1.3 + phase) * 0.7 + sin(uTime * 2.7 + phase * 1.7) * 0.3;
          float gust = 0.6 + 0.4 * sin(uTime * 0.35 + basePos.x * 0.03);
          float a = ${amt} * uWindStrength * gust * h * h;
          transformed.x += sway * a * ${mh};
          transformed.z += cos(uTime * 1.1 + phase) * a * 0.5 * ${mh};
        }`,
      );
    }
    shader.fragmentShader = shader.fragmentShader
      .replace(
        '#include <common>',
        `#include <common>
        uniform float uSnow;
        uniform vec3 uFoliageTint;
        uniform float uAutumnRust;
        uniform vec3 uGroundTint;
        uniform vec3 uSnowColor;
        uniform vec3 uViewUp;`,
      )
      .replace(
        '#include <normal_fragment_maps>',
        `#include <normal_fragment_maps>
        {
          ${p.foliage ? `
          vec3 tinted = diffuseColor.rgb * uFoliageTint;
          float hsh = 0.5;
          #ifdef USE_COLOR
            hsh = fract(vColor.r * 37.0 + vColor.g * 11.0 + vColor.b * 17.0);
          #endif
          // jesienią część drzew rdzewieje bardziej
          tinted = mix(tinted, tinted * vec3(1.15, 0.62, 0.45), uAutumnRust * step(0.5, hsh));
          diffuseColor.rgb = mix(diffuseColor.rgb, tinted, ${p.foliage.toFixed(2)});` : ''}
          ${p.ground ? 'diffuseColor.rgb *= uGroundTint;' : ''}
          ${p.snow ? `
          float upness = dot(normalize(normal), normalize(uViewUp));
          float snowMask = smoothstep(0.3, 0.7, upness) * uSnow * ${p.snow.toFixed(2)};
          diffuseColor.rgb = mix(diffuseColor.rgb, uSnowColor, snowMask);` : ''}
        }`,
      );
  };
  material.customProgramCacheKey = () => `patch-${JSON.stringify(p)}`;
  material.needsUpdate = true;
}

/** Zgodność wstecz: sam wiatr. */
export function applyWind(material, amount = 0.05, maxHeight = 3) {
  return patchMaterial(material, { wind: { amount, maxHeight } });
}
