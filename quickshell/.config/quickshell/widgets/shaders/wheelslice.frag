#version 440
// One slice of the wallpaper wheel: a piece of a ring, cut out of a picture,
// with that picture's accent colour along the inner edge. See build.sh.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;      // this item, px
    vec2 picture;   // the picture as drawn, px
    float outer;    // the ring's radii, px
    float inner;
    float halfAngle;
    float gap;
    float strip;    // height of the accent strip, px
    float light;
    float loaded;   // 0 until the picture is in
    vec4 accent;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec2 at = qt_TexCoord0 * size;
    vec2 p = vec2(at.x - size.x * 0.5, outer - at.y);
    float r = length(p);
    float side = halfAngle - abs(atan(p.x, p.y));
    // Distance to the nearest edge, positive inside; corners slightly round.
    float toSide = r * sin(clamp(side, -1.5, 1.5)) - gap * 0.5;
    float toRing = min(outer - r, r - inner);
    const float c = 3.0;
    vec2 q = vec2(c) - vec2(toSide, toRing);
    float d = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - c;
    float shape = clamp(0.5 - d, 0.0, 1.0);

    float mid = (size.y) * 0.5;
    vec2 uv = vec2(at.x - size.x * 0.5, at.y - mid) / picture + 0.5;
    vec3 col = texture(source, clamp(uv, 0.0, 1.0)).rgb;
    col = mix(accent.rgb * 0.25, col, loaded) * light;
    col = mix(col, accent.rgb * min(1.0, light + 0.1), clamp(inner + strip - r + 0.5, 0.0, 1.0));
    fragColor = vec4(col, 1.0) * shape * qt_Opacity;
}
