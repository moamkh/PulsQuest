#version 300 es
precision highp float;
precision highp int;
in vec3 N;
in vec4 C;
in vec3 P;
uniform vec3 uId;
uniform int uPick;
uniform int uKind; // 0 bone, 1 muscle, 2 organ, 3 legacy avatar, 4 streamed avatar
uniform int uState; // 0 ordinary, 1 record, 2 selection
out vec4 pixel;
void main() {
    if (uPick != 0) { pixel=vec4(uId,1.0); return; }
    vec3 n = normalize(N);
    if (n.z < 0.0) n=-n;
    vec3 light = normalize(vec3(-0.48,0.73,0.62));
    float key = max(dot(light,n)*0.82+0.18,0.0);
    float fill = max(dot(n,normalize(vec3(0.84,0.12,0.44))),0.0);
    float edge = pow(1.0-clamp(n.z,0.0,1.0),3.0);
    float reflected = max(dot(n,normalize(light+vec3(0.,0.,1.))),0.);
    float soft = pow(reflected,10.);
    float sheen = pow(reflected,46.);
    vec3 base = C.rgb;
    float spec = 0.16;
    if (uKind==1) {
        // Separate pale aponeuroses from muscular tissue by the baked chroma.
        float fibre = smoothstep(0.19,0.62,1.0-C.g/max(C.r,0.001));
        vec3 tissue = vec3(C.r*1.74,C.g*1.06,C.b*1.32);
        vec3 fascia = C.rgb*vec3(1.55,1.66,1.77);
        base = mix(fascia,tissue,fibre);
        spec=0.068;
    } else if (uKind==0) {
        base *= vec3(1.10,1.055,1.04);
        spec=0.055;
    } else if (uKind==3) {
        base = C.rgb * vec3(1.06,0.92,1.04);
        if(P.y<1.016 && P.y>0.69 && abs(P.x)<0.18)base=vec3(0.043,0.073,0.145);
        spec=0.09;
    }
    if (uState!=0 && uKind!=4) {
        float shape=clamp(max(base.r,max(base.g,base.b))*1.2,0.21,1.);
        vec3 tint = uState==1 ? vec3(1.0,0.42,0.035) : vec3(0.045,1.0,0.70);
        base=mix(base,tint*(0.34+shape*0.7),0.94);
    }
    vec3 lit;
    if (uKind==4) {
        base = C.rgb*(.43+.64*max(dot(n,normalize(vec3(-.48,.65,.6))),0.)+.12*max(n.z,0.));
        base += vec3(.034,.060,.076)*pow(1.-abs(n.z),3.);
        float textile = 1.0-smoothstep(.04,.12,abs(C.a-.5));
        vec2 weavePosition = vec2(P.x+P.z,P.y)*220.;
        vec2 thread = abs(fract(weavePosition)-.5);
        vec2 width = max(fwidth(weavePosition),vec2(.001));
        vec2 lines = 1.0-smoothstep(vec2(0.),width+vec2(.025),thread);
        float weave = (lines.x+lines.y)*.5;
        base *= 1.0+textile*(weave-.5)*.055;
        if (uState!=0) {
            float shape=clamp(max(base.r,max(base.g,base.b))*1.2,0.21,1.);
            vec3 tint = uState==1 ? vec3(1.0,0.42,0.035) : vec3(0.045,1.0,0.70);
            base=mix(base,tint*(0.34+shape*0.7),0.94);
        }
        lit = base + vec3(.024)*pow(max(dot(n,normalize(vec3(-.24,.35,.9))),0.),30.);
    } else {
        vec3 studio = vec3(0.26,0.26,0.31) + key*vec3(1.09,1.01,0.92) + fill*vec3(0.24,0.30,0.40);
        lit=base*studio + vec3(1.,0.88,0.77)*spec*(0.34*soft+0.63*sheen);
        lit+=edge*vec3(0.085,0.12,0.17)*(0.48+0.52*fill);
    }
    pixel=vec4(pow(clamp(lit,0.,1.),vec3(0.454545)),1.);
}
