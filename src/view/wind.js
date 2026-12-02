// Wiatr: delikatne kołysanie drzew, krzaków i trawy liczone na karcie graficznej.
// Modyfikujemy shader materiału – wierzchołki wyżej nad ziemią bujają się mocniej.
export const windUniforms = {
  uTime: { value: 0 },
  uWindStrength: { value: 1 },
};

/**
 * @param material  materiał Three.js
 * @param amount    siła kołysania (w metrach na metr wysokości)
 * @param maxHeight wysokość, od której kołysanie jest pełne
 */
export function applyWind(material, amount = 0.05, maxHeight = 3) {
  material.onBeforeCompile = (shader) => {
    shader.uniforms.uTime = windUniforms.uTime;
    shader.uniforms.uWindStrength = windUniforms.uWindStrength;
    shader.vertexShader = shader.vertexShader
      .replace(
        '#include <common>',
        `#include <common>
        uniform float uTime;
        uniform float uWindStrength;`,
      )
      .replace(
        '#include <begin_vertex>',
        `#include <begin_vertex>
        {
          vec3 basePos = vec3(0.0);
          #ifdef USE_INSTANCING
            basePos = instanceMatrix[3].xyz;
          #endif
          basePos += modelMatrix[3].xyz;
          float h = clamp(position.y / ${maxHeight.toFixed(2)}, 0.0, 1.0);
          float phase = basePos.x * 0.21 + basePos.z * 0.17;
          float sway = sin(uTime * 1.3 + phase) * 0.7 + sin(uTime * 2.7 + phase * 1.7) * 0.3;
          float gust = 0.6 + 0.4 * sin(uTime * 0.35 + basePos.x * 0.03);
          float a = ${amount.toFixed(4)} * uWindStrength * gust * h * h;
          transformed.x += sway * a * ${maxHeight.toFixed(2)};
          transformed.z += cos(uTime * 1.1 + phase) * a * 0.5 * ${maxHeight.toFixed(2)};
        }`,
      );
  };
  material.customProgramCacheKey = () => `wind-${amount}-${maxHeight}`;
  return material;
}
