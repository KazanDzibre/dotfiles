#version 440
// A very soft, dark version of a picture, filling the screen. The pictures
// are loaded tiny and smoothed here, which costs far less than a real blur.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 texels;
    float blend;
    float light;
};
layout(binding = 1) uniform sampler2D first;
layout(binding = 2) uniform sampler2D second;

// Cubic B-spline weights, so the enlarged pixels never show.
vec4 cubic(float v) {
    vec4 n = vec4(1.0, 2.0, 3.0, 4.0) - v;
    vec4 s = n * n * n;
    float x = s.x, y = s.y - 4.0 * s.x, z = s.z - 4.0 * s.y + 6.0 * s.x;
    return vec4(x, y, z, 6.0 - x - y - z) / 6.0;
}

vec3 smoothly(sampler2D tex, vec2 uv) {
    vec2 at = uv * texels - 0.5, f = fract(at), base = floor(at);
    vec4 wx = cubic(f.x), wy = cubic(f.y);
    vec3 sum = vec3(0.0);
    for (int j = 0; j < 4; j++)
        for (int i = 0; i < 4; i++)
            sum += texture(tex, clamp((base + vec2(float(i), float(j)) - 0.5) / texels, 0.01, 0.99)).rgb * wx[i] * wy[j];
    return sum;
}

void main() {
    vec3 col = mix(smoothly(first, qt_TexCoord0), smoothly(second, qt_TexCoord0), blend);
    col = mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.15) * light;
    // A pinch of noise: large dark gradients band otherwise.
    float n = fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453);
    fragColor = vec4(max(col + (n - 0.5) / 160.0, 0.0), 1.0) * qt_Opacity;
}
