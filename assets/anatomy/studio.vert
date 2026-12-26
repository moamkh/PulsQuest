#version 300 es
precision highp float;
precision highp int;
layout(location=0) in vec3 point;
layout(location=1) in vec3 normal;
layout(location=2) in vec4 pigment;
layout(location=3) in vec4 deformation0;
layout(location=4) in vec4 deformation1;
layout(location=5) in vec4 deformation2;
layout(location=6) in vec4 deformation3;
layout(location=7) in vec4 deformation4;
layout(location=8) in vec4 deformation5;
uniform mat4 uMvp;
uniform mat4 uModel;
uniform vec4 uShape;
uniform vec4 uGain[3];
uniform vec3 uShapeAdjust;
uniform float uHeight;
uniform int uKind;
out vec3 N;
out vec4 C;
out vec3 P;
void main() {
    P = point * 0.0001;
    float core = smoothstep(0.84,1.0,P.y)*(1.0-smoothstep(1.15,1.32,P.y));
    float body = 1.0-smoothstep(1.38,1.51,P.y);
    if (uKind==3) {
        float size = mix(1.0, uShape.x * mix(uShape.w,uShape.z,core),body);
        P.xz *= size;
        P.y = 0.86+(P.y-0.86)*uShape.y;
    } else {
        if (uKind==1) {
            float size = mix(1.0, uShape.x * mix(uShape.w,uShape.z,core),body);
            P.xz *= size;
        }
        if (uKind==4) {
            P.xz += (
                deformation0.xy*uGain[0].x + deformation0.zw*uGain[0].y +
                deformation1.xy*uGain[0].z + deformation1.zw*uGain[0].w +
                deformation2.xy*uGain[1].x + deformation2.zw*uGain[1].y +
                deformation3.xy*uGain[1].z + deformation3.zw*uGain[1].w +
                deformation4.xy*uGain[2].x + deformation4.zw*uGain[2].y +
                deformation5.xy*uGain[2].z + deformation5.zw*uGain[2].w
            )*0.0001;
            P.x += (
                deformation2.xy.x*uShapeAdjust.x +
                (deformation2.zw.x+deformation3.xy.x)*uShapeAdjust.y +
                deformation3.zw.x*uShapeAdjust.z
            )*0.0001;
            P.z -= (
                deformation2.xy.y*uShapeAdjust.x +
                (deformation2.zw.y+deformation3.xy.y)*uShapeAdjust.y +
                deformation3.zw.y*uShapeAdjust.z
            )*0.0001;
        }
        P.y = 0.86+(P.y-0.86)*uHeight;
    }
    gl_Position = uMvp * vec4(P, 1.0);
    N = normalize(mat3(uModel) * normal);
    C = pigment;
}
