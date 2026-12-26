#version 100
precision highp float;
precision highp int;
attribute vec3 point;
attribute vec3 normal;
attribute vec3 pigment;
uniform mat4 uMvp;
uniform mat4 uModel;
uniform vec4 uShape;
uniform int uKind;
varying vec3 N;
varying vec3 C;
varying vec3 P;
void main() {
    P = point * 0.0001;
    if (uKind==3) {
        float core = smoothstep(0.84,1.0,P.y)*(1.0-smoothstep(1.15,1.32,P.y));
        float body = 1.0-smoothstep(1.38,1.51,P.y);
        float size = mix(1.0, uShape.x * mix(uShape.w,uShape.z,core),body);
        P.xz *= size;
        P.y = 0.86+(P.y-0.86)*uShape.y;
    }
    gl_Position = uMvp * vec4(P, 1.0);
    N = normalize(mat3(uModel) * normal);
    C = pigment;
}
