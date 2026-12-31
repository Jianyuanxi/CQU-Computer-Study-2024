// 律动可视化原生库 libvisual.so：XComponent + EGL + OpenGL ES 3.0
// 「音域回响」地形：96×96 根细小方柱，起伏全部在顶点着色器里算；独立渲染线程，界面线程只传频段和节拍
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <ace/xcomponent/native_interface_xcomponent.h>
#include <hilog/log.h>
#include <napi/native_api.h>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstring>
#include <mutex>
#include <random>
#include <thread>
#include <vector>

#undef LOG_TAG
#define LOG_TAG "SLQJ_GL"
#define LOGE(...) OH_LOG_Print(LOG_APP, LOG_ERROR, 0xFF01, LOG_TAG, __VA_ARGS__)
#define LOGI(...) OH_LOG_Print(LOG_APP, LOG_INFO, 0xFF01, LOG_TAG, __VA_ARGS__)

namespace {
constexpr int NG = 120;             // 每边方柱数：120×120 细小方柱（比网页版 128 少 12% 顶点）
// 地形边长（世界单位）；CS 是每根方柱占的格宽，NV 是方柱总数
constexpr float SPAN = 24.f;
constexpr float CS = SPAN / NG;
constexpr int NV = NG * NG;
constexpr int NSTAR = 720;          // 远处星空：数量多、颗粒小，铺出纵深
constexpr int NRIVER = 360;         // 歌词周围流动的光点
// 同时存在的节拍光圈数量（环形缓冲，最老的被覆盖）
constexpr int NRIP = 8;

// ---------- 界面线程写、渲染线程读的共享状态 ----------
// 共享状态：只在持有 g_mu 时读写；渲染线程每帧拷一份快照再使用
struct Shared {
    float bands[8] = {0};           // 八个频段 0~1（已按整首歌峰值归一化）
    float core[3] = {.2f, .9f, .8f}, warm[3] = {1.f, .5f, .2f}, base[3] = {.01f, .015f, .03f};
    float dragYaw = 0.f, dragPitch = 0.f;
    bool playing = false;
    int mode = 0;                   // 0 地形 1 星球 2 丝绸 3 封面粒子
    std::vector<float> beats;       // 待处理的节拍强度
    float lyrProg = 0.f;            // 当前句演唱进度 0~1（逐字点亮）
    float tempo = 1.f;              // 画面流动、自转速度倍率（按歌曲 BPM，0.75～1.35）
};
// g_mu 同时保护 g_sh、g_cover、g_lyr；版本号用原子变量，渲染线程只在变化时才加锁拷贝
std::mutex g_mu;
Shared g_sh;
// 封面像素（96×96 RGBA），单独放，只在换歌时拷贝一次，不随每帧的共享状态复制
constexpr int CV = 96;
std::vector<uint8_t> g_cover;
std::atomic<int> g_coverVer{0};
// 歌词蒙版：ArkTS 把「上一句 / 当前句 / 下一句」画成一张单通道图传进来，换句时才更新
struct LyricMask {
    std::vector<uint8_t> a;
    int w = 0, h = 0;
    float cur[4] = {0, 1, .3f, .7f};   // 当前句在图里的范围：u0,u1,v0,v1（v 从上往下）
};
LyricMask g_lyr;
std::atomic<int> g_lyrVer{0};

// 渲染线程运行标志，Stop() 置 false 后 join 等待退出
std::atomic<bool> g_run{false};
std::atomic<int> g_w{0}, g_h{0};
std::thread g_thread;
// XComponent 提供的原生窗口，EGL surface 建在它上面
OHNativeWindow *g_win = nullptr;

// ---------- 着色器 ----------
// 公共片段：噪声函数，拼接进需要它的顶点着色器（地形、粒子）
const char *NOISE = R"(
vec3 m289(vec3 x){return x-floor(x/289.)*289.;} vec2 m289(vec2 x){return x-floor(x/289.)*289.;}
vec3 perm(vec3 x){return m289((x*34.+1.)*x);}
float snoise(vec2 v){ // 二维 simplex 噪声（Ashima Arts 公开实现）
  const vec4 C=vec4(.211324865,.366025404,-.577350269,.024390244);
  vec2 i=floor(v+dot(v,C.yy)),x0=v-i+dot(i,C.xx),i1=x0.x>x0.y?vec2(1,0):vec2(0,1);
  vec4 x12=x0.xyxy+C.xxzz; x12.xy-=i1; i=m289(i);
  vec3 p=perm(perm(i.y+vec3(0,i1.y,1))+i.x+vec3(0,i1.x,1));
  vec3 m=max(.5-vec3(dot(x0,x0),dot(x12.xy,x12.xy),dot(x12.zw,x12.zw)),0.); m=m*m; m=m*m;
  vec3 x=2.*fract(p*C.www)-1.,hh=abs(x)-.5,a0=x-floor(x+.5);
  m*=1.792843-.853735*(a0*a0+hh*hh);
  vec3 g; g.x=a0.x*x0.x+hh.x*x0.y; g.yz=a0.yz*x12.xz+hh.yz*x12.yw;
  return 130.*dot(m,g);
})";

// 地形顶点着色器头部：aPos/aNor 是方柱模型，aInst 是每个实例的 (x, z, 随机数)；uS.. 是各频段与时间等 uniform
const char *TER_VS_HEAD = R"(#version 300 es
precision highp float;
layout(location=0) in vec3 aPos; layout(location=1) in vec3 aNor; layout(location=2) in vec3 aInst;
uniform mat4 uVP; uniform float uS,uT,uSub,uBass,uLM,uMid,uHM,uEn,uRootC,uRootS;
uniform vec4 uRip[8];
out float vElev; out float vR; out vec2 vRip; out float vTop; out float vRel; out vec2 vFace; out float vRnd;
)";
// 地形顶点着色器主体：起伏、光圈全在 GPU 里算，CPU 只传 8 个频段值和光圈参数
const char *TER_VS_MAIN = R"(
void main(){
  // 尺度换算：参考效果的地形边长约 168，这里是 24，距离和高度都按 K=1/7 缩放
  const float K=.143;
    // p 是方柱在地面的位置，rnd 是它固定的随机数（用来错开细节），r 是离中心的距离
  vec2 p=aInst.xy; float rnd=aInst.z, r=length(p);
  // 整体按离中心的距离压低：中心一圈满幅，往外迅速变矮，形成「中间高、四周矮」的山丘
  float fall=smoothstep(8.6,4.3,r);
  float idle=mix(snoise(p*.35+vec2(uT*.1,uT*.05))*.5+.5, sin(p.x*1.05+p.y*.7-uT*.6)*.5+.5, .35)*.8*K*fall;
  // 各频段各管一片：超低音只顶中心、低音在中心附近冒高、中低音大片起伏、中音斜着流过、中高音只在外圈零星冒尖
  float a=uSub*smoothstep(3.6,0.,r)*5.
        +uBass*smoothstep(5.,.7,r+snoise(p*.7-vec2(0.,uT*.2))*.7)*smoothstep(0.,1.,rnd+.35)*4.
        +uLM*(snoise(p*.35+vec2(uT*.1,0.))*.5+.5)*2.5
        +uMid*max(0.,sin(p.x*1.4+p.y*1.4+snoise(p*.7)*2.-uT*2.))*3.
        +(fract(rnd*13.3)>.8?uHM*smoothstep(1.4,6.4,r)*fract(rnd*7.7)*2.5:0.)
        +(rnd>.99?uEn*5.:0.);
    // 乘上距离衰减，再减 0.2 去掉底噪（小信号不起伏），最后按 K 缩放到场景尺度
  a=max(0.,a*fall-.2)*K;
  // 节拍光圈：从一个点向外扩散的高斯波环，经过处方柱抬高并染主题色；强拍外加一圈更快更细的白环
  float rip=0.,rn=0.,rw=0.;
  for(int i=0;i<8;i++){
    vec4 d=uRip[i];
    if(d.w!=0.){
      bool wh=d.w<0.; float age=uT-d.z, rad=age*(wh?18.:13.)*K;
      float dd=length(p-d.xy)-rad;
      float pulse=exp(-dd*dd/((wh?1.35:5.5)*K*K))*exp(-rad/((wh?12.:26.)*K))*(1.-smoothstep(2.1,4.8,age))*abs(d.w);
      rip+=pulse*(wh?1.15:3.35)*K; if(wh) rw+=pulse; else rn+=pulse;
    }
  }
    // 总高度 = 待机波动 + 频段起伏 + 光圈抬升；其余 varying 传给片元着色器上色
  vElev=idle+a+rip; vRip=vec2(min(rn,1.),min(rw,1.)); vR=r; vRnd=rnd;
  vRel=aPos.y; vTop=aNor.y; vFace=aPos.xz+.5;
    // 柱高至少 0.05，保证平地也有一层薄薄的柱顶
  float h=.05+vElev;
    // 柱子宽度取格宽的 86%，柱与柱之间留出缝隙，才看得出一根根的方柱
  vec3 w=vec3(p.x+aPos.x*uS*.86, aPos.y*h, p.y+aPos.z*uS*.86);
  w.xz=vec2(uRootC*w.x+uRootS*w.z, -uRootS*w.x+uRootC*w.z);   // 场景缓慢自转
  gl_Position=uVP*vec4(w,1.);
})";
// 地形片元着色器：柱顶亮、柱身暗，抬得越高越亮，光圈经过时染主题色，最后做色调映射
const char *TER_FS = R"(#version 300 es
precision mediump float;
in float vElev; in float vR; in vec2 vRip; in float vTop; in float vRel; in vec2 vFace; in float vRnd;
uniform float uT,uPres,uAir;
uniform vec3 uBase1,uBase2,uCore,uEdge,uWarm,uHi;
out vec4 o;
void main(){
    // lift：抬升程度 0~1，决定亮度；near：离中心越远越淡
  float lift=clamp(vElev/1.5,0.,1.);
  float near=1.-smoothstep(6.,11.,vR);
  vec3 hue=mix(mix(uCore,uEdge,fract(vRnd*11.)),uWarm,clamp(.5-vR/14.,0.,1.)*.6);
  vec3 lit=mix(uBase2,hue*1.45,.09+.91*smoothstep(0.,.45,lift))*near;   // 平地只有微光，抬起来才亮
  // 光圈经过：染成主题高光色并提亮，白环直接加白
  lit=mix(lit,uHi,clamp(vRip.x*.82,0.,.72))+uHi*vRip.x*.6+vec3(1.)*vRip.y*1.1;
  vec3 c;
  if(vTop>.5){
    vec2 f=min(vFace,1.-vFace); float rim=1.-smoothstep(.02,.09,min(f.x,f.y));
    c=lit*(.3+rim*(.9+lift*1.2));                                       // 顶面描一圈亮边
    float spark=step(.984-uPres*.05,fract(vRnd*53.))*(.5+.5*sin(uT*30.+vRnd*90.));
    float dust=step(.95,fract(vRnd*31.))*step(lift,.1);
    c+=mix(uHi,vec3(1.),.5)*(spark*(uPres+.2)+dust*uAir*1.5)*near;
  } else {
    c=mix(mix(uBase1,uBase2,vRel*near),lit*.5,smoothstep(.8,1.,vRel)*lift*.7);   // 柱身暗，只有靠顶那一截亮
  }
  c=mix(c,uBase1,smoothstep(7.,11.,vR)*.45);
  c=vec3(1.)-exp(-c*1.4);                                           // 色调映射，亮处不爆白
  o=vec4(c,1.-smoothstep(9.,12.,vR));
})";
// 天空：全屏三角形画竖直渐变，地平线附近一圈主题色光晕，节拍时轻微变亮
const char *SKY_VS = R"(#version 300 es
out vec2 vUv;
void main(){ vec2 p=vec2(float((gl_VertexID<<1)&2),float(gl_VertexID&2)); vUv=p; gl_Position=vec4(p*2.-1.,0.,1.); })";
const char *SKY_FS = R"(#version 300 es
precision mediump float;
in vec2 vUv; uniform vec3 uBase,uCore; uniform float uHor,uPunch; out vec4 o;
void main(){
  float d=vUv.y-uHor;
  float glow=exp(-d*d*18.)*(.55+uPunch*.35);
  vec3 c=uBase*(.6+vUv.y*.5)+uCore*glow*.28+uCore*exp(-pow((vUv.x-.5)*1.6,2.)-d*d*6.)*.08;
  o=vec4(c,1.);
})";
// 粒子视觉：9216 个点，位置全在顶点着色器里按 gl_VertexID 算，不占顶点缓冲
const char *PV_VS_HEAD = R"(#version 300 es
precision highp float;
uniform mat4 uVP; uniform float uPx,uT,uBass,uMid,uHi,uPunch,uRootC,uRootS,uHasCover; uniform int uMode;
uniform vec3 uCore,uWarm,uHiC; uniform sampler2D uCover;
out vec3 vC;
float h1(float n){return fract(sin(n)*43758.5453);}
)";
const char *PV_VS_MAIN = R"(
void main(){
  int i=gl_VertexID; float fi=float(i);
  float u=float(i%96)/95., v=float(i/96)/95.;
  float rnd=h1(fi*.137+1.3);
  vec3 p; vec3 col; float sz=.08, br=1.;
  if(uMode==1){            // 星球：斐波那契球面，低音鼓起、中音在赤道流动，外圈一道光环
    float y=1.-2.*(fi+.5)/9216., rr=sqrt(1.-y*y), th=2.39996*fi;
    vec3 d=vec3(cos(th)*rr,y,sin(th)*rr);
    float n=snoise(d.xz*1.6+vec2(uT*.3,d.y*2.)), lat=1.-abs(y);
    float disp=uBass*.55*(n*.5+.5)+uMid*.35*lat*(sin(th*3.+uT*2.)*.5+.5)+uPunch*.35+uHi*.3*step(.93,rnd);
    p=d*(2.2+disp*.9);
    col=mix(uCore,uWarm,clamp(disp*1.2+(y*.5+.5)*.3,0.,1.)); br=.35+disp*1.4; sz=.07+disp*.05;
    if(rnd>.88){ float a=fi*.731+uT*.25, R=3.7+rnd*1.+uBass*.4;
      p=vec3(cos(a)*R,(h1(fi)-.5)*.2,sin(a)*R); col=mix(uCore,uHiC,.5); br=.4+uPunch*.6; sz=.05; }
    p.y+=.9;   // 星球放低，给上方的歌词留位置
  } else if(uMode==2){     // 丝绸：一张起伏的粒子绸面，节拍从中心鼓起
    vec2 g=(vec2(u,v)-.5)*vec2(22.,18.); float r=length(g);
    float y=sin(g.x*.45+uT*1.1)*.55*(.5+uBass)+sin(g.y*.6-uT*1.4+g.x*.2)*.45*(.4+uMid)
           +snoise(g*.15+vec2(uT*.2,0.))*.6+uPunch*1.4*exp(-r*r/18.);
    p=vec3(g.x,y+.6,g.y);
    float k=clamp(y*.5+.5,0.,1.);
    col=mix(uCore*.6,uWarm,k); br=.22+k*.9+uHi*.5*step(.97,rnd); sz=.075;
  } else {                 // 封面：封面像素铺成竖立的粒子画，亮处随低音前凸，节拍时粒子散开再聚回
    vec2 g=(vec2(u,v)-.5)*4.4; float r=length(g);
    vec3 tc=uHasCover>.5?texture(uCover,vec2(u,v)).rgb:mix(uCore,uWarm,v);
    float lum=dot(tc,vec3(.299,.587,.114));
    float z=lum*(.2+uBass*.7)+sin(r*3.-uT*3.)*.12*uMid+uPunch*.5*exp(-r*r/3.);
    vec3 jit=(vec3(h1(fi),h1(fi+7.),h1(fi+13.))-.5)*(.015+uPunch*.15);
    p=vec3(g.x,-g.y+.7,z)+jit;   // 放低，上方留给歌词
    col=tc*1.1; br=.75+lum*.35+uPunch*.3; sz=.075;
  }
  p.xz=vec2(uRootC*p.x+uRootS*p.z,-uRootS*p.x+uRootC*p.z);
  vec4 c=uVP*vec4(p,1.); gl_Position=c; gl_PointSize=clamp(sz*uPx/c.w,1.,32.); vC=col*br;
})";
// 通用点精灵着色器：星空和流动光点共用，点大小按距离透视缩小，片元里画成柔和的圆形光斑
const char *PT_VS = R"(#version 300 es
precision highp float;
layout(location=0) in vec4 aP; layout(location=1) in vec3 aC;
uniform mat4 uVP; uniform float uPx;
out vec3 vC;
void main(){ vec4 c=uVP*vec4(aP.xyz,1.); gl_Position=c; gl_PointSize=clamp(aP.w*uPx/c.w,1.,48.); vC=aC; })";
const char *PT_FS = R"(#version 300 es
precision mediump float;
in vec3 vC; out vec4 o;
void main(){ vec2 d=gl_PointCoord-.5; float r=dot(d,d); if(r>.25) discard; float a=exp(-r*16.); o=vec4(vC*a,1.); })";

// ---------- 后期：泛光（提亮部 → 1/4 分辨率两轮高斯模糊 → 叠回）+ 节拍色散 + 暗角 + 颗粒 ----------
const char *BRIGHT_FS = R"(#version 300 es
precision mediump float;
in vec2 vUv; uniform sampler2D uTex; uniform vec2 uTexel; uniform float uThr; out vec4 o;
void main(){
  vec3 c=(texture(uTex,vUv+uTexel*vec2(-1.5,-1.5)).rgb+texture(uTex,vUv+uTexel*vec2(1.5,-1.5)).rgb
         +texture(uTex,vUv+uTexel*vec2(-1.5,1.5)).rgb+texture(uTex,vUv+uTexel*vec2(1.5,1.5)).rgb)*.25;
    // 取亮度最大通道，超过阈值的部分才保留进泛光
  float l=max(c.r,max(c.g,c.b));
  o=vec4(c*smoothstep(uThr,uThr+.35,l),1.);
})";
const char *BLUR_FS = R"(#version 300 es
precision mediump float;
in vec2 vUv; uniform sampler2D uTex; uniform vec2 uDir; out vec4 o;
void main(){
    // 9 点高斯模糊权重（中心 + 两侧各 4 个）
  const float w0=.227027,w1=.1945946,w2=.1216216,w3=.054054,w4=.016216;
  vec3 c=texture(uTex,vUv).rgb*w0;
  c+=(texture(uTex,vUv+uDir).rgb+texture(uTex,vUv-uDir).rgb)*w1;
  c+=(texture(uTex,vUv+uDir*2.).rgb+texture(uTex,vUv-uDir*2.).rgb)*w2;
  c+=(texture(uTex,vUv+uDir*3.).rgb+texture(uTex,vUv-uDir*3.).rgb)*w3;
  c+=(texture(uTex,vUv+uDir*4.).rgb+texture(uTex,vUv-uDir*4.).rgb)*w4;
  o=vec4(c,1.);
})";
const char *COMP_FS = R"(#version 300 es
precision mediump float;
in vec2 vUv; uniform sampler2D uScene,uBlur; uniform float uBloom,uPunch,uT; out vec4 o;
float hash(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
void main(){
  vec2 d=vUv-.5; float ca=.006*uPunch;                       // 节拍时红蓝通道错开一点
  vec3 c=vec3(texture(uScene,vUv+d*ca).r,texture(uScene,vUv).g,texture(uScene,vUv-d*ca).b);
  c+=texture(uBlur,vUv).rgb*uBloom;
  c*=1.-dot(d,d)*.85;                                         // 暗角
  c+=(hash(vUv*vec2(1317.,911.)+fract(uT))-.5)*.03;           // 胶片颗粒
  o=vec4(c,1.);
})";

// ---------- 场景歌词：悬浮在 3D 空间里的发光字面板 + 周围流动的光点 ----------
// 面板是歌词专用相机下的一块倾斜平面：上下句在后、当前句在前，当前句背后叠几层暗色做出厚度
// uQuad 是面板平面内的矩形，uUV 是对应的蒙版范围（u0,v0,u1,v1，v 从上往下），uZ 是前后层次
const char *LYR_VS = R"(#version 300 es
uniform mat4 uMVP; uniform vec4 uQuad,uUV; uniform float uZ; out vec2 vUv;
void main(){ vec2 c=vec2(float(gl_VertexID&1),float(gl_VertexID>>1));
  vUv=vec2(mix(uUV.x,uUV.z,c.x),mix(uUV.w,uUV.y,c.y));
  gl_Position=uMVP*vec4(mix(uQuad.xy,uQuad.zw,c),uZ,1.); })";
// 当前句：已唱部分亮、唱到的位置有一道光边，一道斜光周期扫过；上下两句暗一些（亮度已写进蒙版）
// uPass：0 字本身；1 字后面的暗晕（压住背景让字看得清）；2 厚度层（主题色深色）
const char *LYR_FS = R"(#version 300 es
precision mediump float;
in vec2 vUv; uniform sampler2D uMap; uniform float uOp,uProg,uT,uKick; uniform int uPass; uniform vec4 uCur;
uniform vec3 uBase,uHi,uGlow; out vec4 o;
void main(){
      // 第 1 遍：当前句后面的椭圆形暗晕，压住背景让字更清楚
  if(uPass==1){
    vec2 d=(vUv-vec2((uCur.x+uCur.y)*.5,(uCur.z+uCur.w)*.5))/vec2(max(.2,(uCur.y-uCur.x)*.62),.42);
    float a=exp(-dot(d,d)*2.2)*.42*uOp; o=vec4(0.,0.,0.,a); return;
  }
    // 蒙版是单通道图，亮度就是文字的不透明度
  float m=texture(uMap,vUv).r; if(m<.01) discard;
  if(uPass==2){ float a=m*uOp*.9; o=vec4(uGlow*.22*a,a); return; }
  float inCur=step(uCur.z,vUv.y)*step(vUv.y,uCur.w);
  float p=clamp((vUv.x-uCur.x)/max(.001,uCur.y-uCur.x),0.,1.);
    // fill：已唱到的部分（横向小于进度）；edge：进度线处的亮边；sweep：周期扫过的斜向光带
  float fill=(1.-smoothstep(uProg,uProg+.06,p))*inCur;
  float edge=(1.-smoothstep(0.,.07,abs(p-uProg)))*inCur*step(.001,uProg)*step(uProg,.999);
  float sweep=(1.-smoothstep(0.,.06,abs(vUv.x+vUv.y*.35-(fract(uT*.18)*1.7-.25))))*inCur;
  vec3 c=mix(uBase,uHi,fill*.9+(1.-inCur)*0.)+uGlow*(edge*.55+sweep*.3+uKick*.1*inCur);
  float a=m*uOp; o=vec4(c*a,a);
})";
// 光点沿当前句左右流动，上下轻轻起伏，两端淡入淡出
const char *RIV_VS = R"(#version 300 es
uniform vec4 uRect; uniform float uT,uKick,uOp,uPx,uCy,uCh; uniform vec3 uCore,uHiC; out vec3 vC;
float h(float n){return fract(sin(n)*43758.5453);}
void main(){
  float s=float(gl_VertexID)+1.;
  float sp=.025+h(s*2.3)*.05, f=fract(h(s*3.1)+uT*sp), lane=h(s*1.7);
  float x=mix(uRect.x-.04,uRect.z+.04,f);
  float y=uCy+(lane-.5)*uCh*1.5+sin(f*6.283*(.8+h(s*4.)*.6)+uT*.4+s)*uCh*.22;
  float edge=smoothstep(0.,.16,f)*(1.-smoothstep(.84,1.,f));
  float tw=pow(.5+.5*sin(uT*(.6+h(s*7.)*.5)+s),3.);
  gl_Position=vec4(x,y,0.,1.); gl_PointSize=(1.5+h(s*5.)*3.5)*uPx*(1.+uKick*.25);
  vC=mix(uCore,uHiC,h(s*6.)*.6+tw*.4)*edge*(.25+tw*.75)*uOp;
})";

// 离屏渲染目标：帧缓冲 + 颜色纹理 + 可选深度缓冲
struct Tgt { GLuint fbo = 0, tex = 0, depth = 0; int w = 0, h = 0; };
// 尺寸变了才重建离屏目标
void MakeTgt(Tgt &t, int w, int h, bool depth) {
    if (t.w == w && t.h == h && t.fbo != 0) return;
    if (t.fbo != 0) {
        glDeleteFramebuffers(1, &t.fbo); glDeleteTextures(1, &t.tex);
        if (t.depth != 0) glDeleteRenderbuffers(1, &t.depth);
    }
    t = Tgt{}; t.w = w; t.h = h;
    glGenTextures(1, &t.tex); glBindTexture(GL_TEXTURE_2D, t.tex);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glGenFramebuffers(1, &t.fbo); glBindFramebuffer(GL_FRAMEBUFFER, t.fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, t.tex, 0);
    if (depth) {
        glGenRenderbuffers(1, &t.depth); glBindRenderbuffer(GL_RENDERBUFFER, t.depth);
        glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH_COMPONENT24, w, h);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, t.depth);
    }
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
}

// 编译单个着色器；失败时把编译日志打到 hilog，方便调试
GLuint Compile(GLenum type, const std::string &src) {
    GLuint s = glCreateShader(type);
    const char *p = src.c_str();
    glShaderSource(s, 1, &p, nullptr);
    glCompileShader(s);
    GLint ok = 0;
    glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        char buf[1024];
        glGetShaderInfoLog(s, sizeof(buf), nullptr, buf);
        LOGE("shader: %{public}s", buf);
    }
    return s;
}
// 编译并链接顶点+片元着色器，返回程序对象
GLuint Program(const std::string &vs, const std::string &fs) {
    GLuint p = glCreateProgram();
    glAttachShader(p, Compile(GL_VERTEX_SHADER, vs));
    glAttachShader(p, Compile(GL_FRAGMENT_SHADER, fs));
    glLinkProgram(p);
    GLint ok = 0;
    glGetProgramiv(p, GL_LINK_STATUS, &ok);
    if (!ok) {
        char buf[1024];
        glGetProgramInfoLog(p, sizeof(buf), nullptr, buf);
        LOGE("link: %{public}s", buf);
    }
    return p;
}

// ---------- 小矩阵工具（列主序） ----------
// 4x4 矩阵，列主序（和 OpenGL 一致），m[12..14] 是平移
struct M4 { float m[16]; };
// 透视投影：fy 垂直视角（弧度），asp 宽高比，n/f 近远裁剪面
M4 Persp(float fy, float asp, float n, float f) {
    M4 r{}; float t = 1.f / std::tan(fy / 2);
    r.m[0] = t / asp; r.m[5] = t; r.m[10] = (f + n) / (n - f); r.m[11] = -1; r.m[14] = 2 * f * n / (n - f);
    return r;
}
// 观察矩阵：相机在 e，看向 c，上方向固定为 +Y
M4 Look(const float e[3], const float c[3]) {
    float z[3] = {e[0] - c[0], e[1] - c[1], e[2] - c[2]};
    float zl = std::sqrt(z[0] * z[0] + z[1] * z[1] + z[2] * z[2]);
    for (float &v : z) v /= zl;
    float x[3] = {z[2], 0, -z[0]};    // up=(0,1,0) × z
    float xl = std::sqrt(x[0] * x[0] + x[2] * x[2]);
    x[0] /= xl; x[2] /= xl;
    float y[3] = {z[1] * x[2] - z[2] * x[1], z[2] * x[0] - z[0] * x[2], z[0] * x[1] - z[1] * x[0]};
    M4 r{};
    r.m[0] = x[0]; r.m[4] = x[1]; r.m[8] = x[2];
    r.m[1] = y[0]; r.m[5] = y[1]; r.m[9] = y[2];
    r.m[2] = z[0]; r.m[6] = z[1]; r.m[10] = z[2];
    r.m[12] = -(x[0] * e[0] + x[1] * e[1] + x[2] * e[2]);
    r.m[13] = -(y[0] * e[0] + y[1] * e[1] + y[2] * e[2]);
    r.m[14] = -(z[0] * e[0] + z[1] * e[1] + z[2] * e[2]);
    r.m[15] = 1;
    return r;
}
// 平移矩阵
M4 Tr(float x, float y, float z) {
    M4 r{}; r.m[0] = r.m[5] = r.m[10] = r.m[15] = 1; r.m[12] = x; r.m[13] = y; r.m[14] = z;
    return r;
}
// 绕 X 轴旋转（歌词面板后仰）
M4 RotX(float a) {
    M4 r{}; float c = std::cos(a), s = std::sin(a);
    r.m[0] = 1; r.m[5] = c; r.m[6] = s; r.m[9] = -s; r.m[10] = c; r.m[15] = 1;
    return r;
}
// 绕 Y 轴旋转（歌词面板左右摆）
M4 RotY(float a) {
    M4 r{}; float c = std::cos(a), s = std::sin(a);
    r.m[0] = c; r.m[2] = -s; r.m[5] = 1; r.m[8] = s; r.m[10] = c; r.m[15] = 1;
    return r;
}
// 把点投到屏幕（NDC），给歌词光点定位
void Proj(const M4 &m, float x, float y, float z, float &nx, float &ny) {
    float cx = m.m[0] * x + m.m[4] * y + m.m[8] * z + m.m[12];
    float cy = m.m[1] * x + m.m[5] * y + m.m[9] * z + m.m[13];
    float cw = m.m[3] * x + m.m[7] * y + m.m[11] * z + m.m[15];
    nx = cx / cw; ny = cy / cw;
}
// 矩阵乘法 a*b（先应用 b 再应用 a）
M4 Mul(const M4 &a, const M4 &b) {
    M4 o{};
    for (int c = 0; c < 4; ++c)
        for (int r = 0; r < 4; ++r) {
            float s = 0;
            for (int k = 0; k < 4; ++k) s += a.m[k * 4 + r] * b.m[c * 4 + k];
            o.m[c * 4 + r] = s;
        }
    return o;
}

// ---------- 渲染线程 ----------
// 渲染线程主体：建 EGL 环境和全部 GL 资源，然后循环「读共享状态 -> 更新动画 -> 绘制 -> 交换缓冲」。
// 绘制顺序：天空 -> 星空 -> 地形/粒子 -> 歌词 -> 泛光后期，全部先画进离屏 scene 再合成到屏幕。
void RenderLoop() {
    EGLDisplay dpy = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    eglInitialize(dpy, nullptr, nullptr);
    const EGLint cfgAttr[] = {EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_SURFACE_TYPE, EGL_WINDOW_BIT,
                              EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8,
                              EGL_DEPTH_SIZE, 24, EGL_NONE};
    EGLConfig cfg; EGLint n = 0;
    // 选一个支持 ES3、RGBA8、24 位深度的窗口配置
    eglChooseConfig(dpy, cfgAttr, &cfg, 1, &n);
    EGLSurface surf = eglCreateWindowSurface(dpy, cfg, reinterpret_cast<EGLNativeWindowType>(g_win), nullptr);
    const EGLint ctxAttr[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
    EGLContext ctx = eglCreateContext(dpy, cfg, EGL_NO_CONTEXT, ctxAttr);
    if (surf == EGL_NO_SURFACE || ctx == EGL_NO_CONTEXT || !eglMakeCurrent(dpy, surf, surf, ctx)) {
        LOGE("EGL init failed 0x%{public}x", eglGetError());
        return;
    }
    eglSwapInterval(dpy, 1);   // 跟屏幕刷新同步，不空转

    // 编译全部着色器程序：地形 / 星点 / 天空 / 粒子视觉 / 泛光三件套 / 歌词与光点
    GLuint ter = Program(std::string(TER_VS_HEAD) + NOISE + TER_VS_MAIN, TER_FS);
    GLuint pts = Program(PT_VS, PT_FS);
    GLuint sky = Program(SKY_VS, SKY_FS);
    GLuint skyVao;
    glGenVertexArrays(1, &skyVao);
    GLuint pv = Program(std::string(PV_VS_HEAD) + NOISE + PV_VS_MAIN, PT_FS);
    GLuint brightP = Program(SKY_VS, BRIGHT_FS), blurP = Program(SKY_VS, BLUR_FS), compP = Program(SKY_VS, COMP_FS);
    GLuint lyrP = Program(LYR_VS, LYR_FS), rivP = Program(RIV_VS, PT_FS);
    // 歌词两张纹理轮换：新句淡入上浮，旧句淡出上移
    GLuint lyrTex[2];
    glGenTextures(2, lyrTex);
    for (GLuint tx : lyrTex) {
        glBindTexture(GL_TEXTURE_2D, tx);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    }
    // 歌词槽（两个轮换）：cur 当前句范围，aspect 蒙版高宽比，age 已过时间（驱动淡入淡出），on 是否显示
    struct LyrSlot { float cur[4] = {0, 1, .3f, .7f}; float aspect = .34f; float age = 99; bool on = false; };
    LyrSlot slot[2];
    int lyrCur = 0, lyrVer = 0;
    float lyrProgS = 0;
    // scene 是场景主缓冲；b1/b2 是泛光用的 1/3 分辨率缓冲，轮流做横向、纵向模糊
    Tgt scene, b1, b2;
    GLuint coverTex;
    glGenTextures(1, &coverTex);
    glBindTexture(GL_TEXTURE_2D, coverTex);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    int texVer = -1;
    bool hasCover = false;
    float yawUser = 0;   // 封面模式不自转，只跟手
    float lyrYaw = 0, lyrPitch = 0, lyrYawV = 0, lyrPitchV = 0, lyrHold = 0;   // 歌词面板跟手的角度和回弹速度
    int lastMode = -1;

    // 方柱：5 个面（底面看不见不画），每面 2 个三角形
    std::vector<float> cube;
    // 每个面：第 0 项是法线，后 4 项是四边形的顶点
    const float F[5][5][3] = {
        {{1, 0, 0}, {.5f, 0, -.5f}, {.5f, 1, -.5f}, {.5f, 1, .5f}, {.5f, 0, .5f}},
        {{-1, 0, 0}, {-.5f, 0, .5f}, {-.5f, 1, .5f}, {-.5f, 1, -.5f}, {-.5f, 0, -.5f}},
        {{0, 1, 0}, {-.5f, 1, -.5f}, {-.5f, 1, .5f}, {.5f, 1, .5f}, {.5f, 1, -.5f}},
        {{0, 0, 1}, {.5f, 0, .5f}, {.5f, 1, .5f}, {-.5f, 1, .5f}, {-.5f, 0, .5f}},
        {{0, 0, -1}, {-.5f, 0, -.5f}, {-.5f, 1, -.5f}, {.5f, 1, -.5f}, {.5f, 0, -.5f}}};
    // 四边形拆成两个三角形：用顶点下标 1-2-3 和 1-3-4（0 是法线）
    const int idx[6] = {1, 2, 3, 1, 3, 4};
    // 拼顶点数组：每个顶点 6 个 float（位置 xyz + 法线 xyz）
    for (auto &f : F)
        for (int k : idx) cube.insert(cube.end(), {f[k][0], f[k][1], f[k][2], f[0][0], f[0][1], f[0][2]});
    std::mt19937 rng(7);
    std::uniform_real_distribution<float> U(0.f, 1.f);
    std::vector<float> inst(NV * 3);
    for (int j = 0; j < NG; ++j)
        for (int i = 0; i < NG; ++i) {
            int k = j * NG + i;
            // 每个实例：格子中心的 x、z（以原点为中心排布）和一个固定随机数
            inst[k * 3] = (i - (NG - 1) / 2.f) * CS; inst[k * 3 + 1] = (j - (NG - 1) / 2.f) * CS; inst[k * 3 + 2] = U(rng);
        }
    GLuint vao, vb[2];
    glGenVertexArrays(1, &vao); glBindVertexArray(vao);
    glGenBuffers(2, vb);
    glBindBuffer(GL_ARRAY_BUFFER, vb[0]); glBufferData(GL_ARRAY_BUFFER, cube.size() * 4, cube.data(), GL_STATIC_DRAW);
    glEnableVertexAttribArray(0); glVertexAttribPointer(0, 3, GL_FLOAT, GL_FALSE, 24, nullptr);
    glEnableVertexAttribArray(1); glVertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, 24, reinterpret_cast<void *>(12));
    glBindBuffer(GL_ARRAY_BUFFER, vb[1]); glBufferData(GL_ARRAY_BUFFER, inst.size() * 4, inst.data(), GL_STATIC_DRAW);
    // 属性 2 每个实例才前进一次，一次绘制调用画出全部方柱
    glEnableVertexAttribArray(2); glVertexAttribPointer(2, 3, GL_FLOAT, GL_FALSE, 12, nullptr); glVertexAttribDivisor(2, 1);
    const int cubeVerts = static_cast<int>(cube.size() / 6);

    // 星空和漂浮光点：每帧在 CPU 上更新位置（数量少，几百个）
    // 星点：位置、大小、闪烁相位
    struct Star { float x, y, z, s, ph; };
    std::vector<Star> stars(NSTAR);
    for (auto &s : stars) {
        float a = U(rng) * 6.283f, r = 7 + U(rng) * 38;
        float sz = U(rng);
        // 星空绕原点环形分布（半径 7~45），高度 0.5~24.5，大小取平方让小星多、大星少
        s = {std::cos(a) * r, .5f + U(rng) * 24, std::sin(a) * r, .025f + sz * sz * .08f, U(rng) * 6.283f};
    }
    GLuint pvao, pvb;
    glGenVertexArrays(1, &pvao); glBindVertexArray(pvao);
    glGenBuffers(1, &pvb); glBindBuffer(GL_ARRAY_BUFFER, pvb);
    // 每颗星 7 个 float：xyz + 大小 + rgb；动态缓冲，每帧更新
    glBufferData(GL_ARRAY_BUFFER, NSTAR * 7 * 4, nullptr, GL_DYNAMIC_DRAW);
    glEnableVertexAttribArray(0); glVertexAttribPointer(0, 4, GL_FLOAT, GL_FALSE, 28, nullptr);
    glEnableVertexAttribArray(1); glVertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, 28, reinterpret_cast<void *>(16));
    std::vector<float> pdata(NSTAR * 7);

    // 取 uniform 位置的简写
    auto U1 = [&](GLuint p, const char *n) { return glGetUniformLocation(p, n); };
    // sm：平滑后的 8 个频段；rip：NRIP 个光圈，每个 4 个 float（x, z, 起始时间, 强度；强度为负表示白色细环）
    float sm[8] = {0}, rip[NRIP * 4] = {0};
    int ripI = 0;
    // punch 节拍冲击包络；yaw 自转角；pitchOff 俯仰偏移；t 动画时间（受 tempo 影响）；lastBeatT 上次节拍时间
    float punch = 0, yaw = 0, pitchOff = 0, t = 0, lastBeatT = -9, tempoS = 1;
    // 节拍包络（思路参考 Mineradio 的节拍镜头：约 30ms 起、30ms 保持、220ms 落，再平滑一次）
    struct Kick { float start, amp; };
    std::vector<Kick> kicks;
    float wall = 0;
    auto prev = std::chrono::steady_clock::now();

    // ---- 主循环：每帧一次，eglSwapInterval(1) 会让 swap 等垂直同步 ----
    while (g_run.load()) {
        auto now = std::chrono::steady_clock::now();
        // 帧间隔，限制在 50ms 内：卡顿恢复后动画不会一下跳很远
        float dt = std::min(.05f, std::chrono::duration<float>(now - prev).count());
        prev = now;
        Shared s;
        {
            std::lock_guard<std::mutex> lk(g_mu);
            // 加锁拷一份快照，之后不再持锁；节拍和拖动增量是一次性的，取走就清零
            s = g_sh;
            g_sh.beats.clear();
            g_sh.dragYaw = 0; g_sh.dragPitch = 0;
        }
        // 速度倍率平滑过渡，换歌时不突变；暂停时只是慢慢流动
        tempoS += (s.tempo - tempoS) * (1 - std::exp(-dt * 1.5f));
        t += dt * (s.playing ? tempoS : .35f);
        // 频段平滑：上升快、下降慢，画面不抖
        for (int i = 0; i < 8; ++i) {
            float k = s.bands[i] > sm[i] ? 1 - std::exp(-dt * 18) : 1 - std::exp(-dt * 4);
            sm[i] += (s.bands[i] - sm[i]) * k;
        }
        // 节拍：短促包络 + 在随机位置激起涟漪，偶尔一圈白色细涟漪
        wall += dt;
        for (float b : s.beats) {
            // 记录节拍起点（用真实流逝时间 wall，不受速度倍率影响），最多保留 6 个
            kicks.push_back({wall, b});
            if (kicks.size() > 6) kicks.erase(kicks.begin());
            // 普通光圈从中心附近（半径 2.9 内）的随机点扩散；强拍隔一会儿在外圈加一道白色细环
            const bool white = b > .75f && t - lastBeatT > .9f;
            float a = U(rng) * 6.283f, d = white ? 1.4f + U(rng) * 5.f : U(rng) * 2.9f;
            rip[ripI * 4] = std::cos(a) * d; rip[ripI * 4 + 1] = std::sin(a) * d; rip[ripI * 4 + 2] = t;
            rip[ripI * 4 + 3] = white ? -std::min(3.f, b * 1.6f) : std::min(3.f, .4f + b * 1.8f);
            ripI = (ripI + 1) % NRIP;
            lastBeatT = t;
        }
        {
            // 冲击包络：A 起音 30ms、HOLD 保持 30ms、R 回落 220ms（回落段用 smoothstep 曲线）
            const float A = .03f, HOLD = .03f, R = .22f;
            float k = 0;
            for (size_t i = 0; i < kicks.size();) {
                float l = wall - kicks[i].start, v;
                if (l < A) v = l / A;
                else if (l < A + HOLD) v = 1;
                else if (l < A + HOLD + R) { float r = (l - A - HOLD) / R; v = 1 - r * r * (3 - 2 * r); }
                else { kicks.erase(kicks.begin() + static_cast<long>(i)); continue; }
                k = std::max(k, v * kicks[i].amp);
                ++i;
            }
            // 上升快（40/s）回落慢（14/s）再做一次平滑，镜头不抖
            float rate = k > punch ? 1 - std::exp(-dt * 40) : 1 - std::exp(-dt * 14);
            punch += (k - punch) * rate;
        }
        for (int i = 0; i < NRIP; ++i)
            // 光圈存活 4.8 秒，过后强度清零（着色器里到点也已看不见）
            if (rip[i * 4 + 3] != 0 && t - rip[i * 4 + 2] > 4.8f) rip[i * 4 + 3] = 0;

        // 相机：场景缓慢自转，拖动直接改当前角度，松手后从拖到的位置接着转，不回到原角度
        if (s.mode != lastMode) { lastMode = s.mode; yawUser = 0; }
        yaw += dt * .15f * (s.playing ? tempoS : 1.f) + s.dragYaw;
        yawUser += s.dragYaw;   // 封面模式：不自转，只跟手，不回正
        // 歌词面板跟着手转（最多约 50°），松手后弹簧回正，带一点回弹，保证一直读得清
        if (s.dragYaw != 0 || s.dragPitch != 0) {
            lyrYaw = std::max(-.9f, std::min(.9f, lyrYaw + s.dragYaw * 1.2f));
            lyrPitch = std::max(-.4f, std::min(.4f, lyrPitch + s.dragPitch * 1.2f));
            lyrYawV = lyrPitchV = 0; lyrHold = .12f;
        } else if ((lyrHold -= dt) < 0) {
            lyrYawV += (-26.f * lyrYaw - 6.f * lyrYawV) * dt;  lyrYaw += lyrYawV * dt;
            lyrPitchV += (-26.f * lyrPitch - 6.f * lyrPitchV) * dt; lyrPitch += lyrPitchV * dt;
        }
        // 俯仰偏移夹在 [-0.18, 0.35] 弧度，避免拖到看不见地形
        pitchOff = std::max(-.18f, std::min(.35f, pitchOff + s.dragPitch));
        const int W = g_w.load(), H = g_h.load();
        if (W <= 0 || H <= 0) { std::this_thread::sleep_for(std::chrono::milliseconds(16)); continue; }
        // 场景按 0.75 倍分辨率渲染，合成时放大到屏幕：填充量少一半，泛光会柔化边缘，画质差别不明显
        const int SW = W * 3 / 4, SH = H * 3 / 4;
        // 换歌后上传封面纹理（只在版本号变化时拷一次）
        if (g_coverVer.load() != texVer) {
            std::lock_guard<std::mutex> lk(g_mu);
            texVer = g_coverVer.load();
            hasCover = g_cover.size() == static_cast<size_t>(CV * CV * 4);
            if (hasCover) {
                glBindTexture(GL_TEXTURE_2D, coverTex);
                glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, CV, CV, 0, GL_RGBA, GL_UNSIGNED_BYTE, g_cover.data());
            }
        }
        // 每种视觉一套机位：地形俯视、星球平视、丝绸斜看、封面正对
        const float PITCH[4] = {.36f, .12f, .5f, .04f}, DIST[4] = {22.f, 21.f, 18.f, 13.f};
        const int md = s.mode < 0 || s.mode > 3 ? 0 : s.mode;
        // 节拍：镜头只轻轻前推 2%（不抖、不缩视角）；低音持续时慢慢靠近一点
        float pitch = PITCH[md] + pitchOff, dist = DIST[md] * (1.f - punch * .02f - sm[0] * .03f);
        float tgt[3] = {0, 1.1f, 0};
        float eye[3] = {tgt[0], tgt[1] + std::sin(pitch) * dist, std::cos(pitch) * dist};
        M4 P = Persp(50.f * 3.14159f / 180, static_cast<float>(W) / H, .1f, 140);
        P.m[9] = -.1f;   // 镜头中心往下偏，地形落在画面上半部，给底部控件留位置
        M4 VP = Mul(P, Look(eye, tgt));

        // 清屏色取主题底色的 70%
        float bg[3] = {s.base[0] * .7f, s.base[1] * .7f, s.base[2] * .7f};
        // 先画进离屏目标，最后做泛光合成
        MakeTgt(scene, SW, SH, true);
        MakeTgt(b1, SW / 3, SH / 3, false);
        MakeTgt(b2, SW / 3, SH / 3, false);
        glBindFramebuffer(GL_FRAMEBUFFER, scene.fbo);
        glViewport(0, 0, SW, SH);
        // 不依赖 GL 默认状态：模拟器每新建约 3 个上下文就有一个深度函数默认成 GL_NEVER，
        // 地形和歌词整片画不出来（12-10 日志实测 func0x200），所以每帧显式设一遍
        glDepthFunc(GL_LESS); glClearDepthf(1.f); glDepthRangef(0.f, 1.f);
        glBlendEquation(GL_FUNC_ADD); glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
        glDisable(GL_CULL_FACE); glDisable(GL_SCISSOR_TEST); glDisable(GL_STENCIL_TEST);
        glDepthMask(GL_TRUE);
        glClearColor(bg[0], bg[1], bg[2], 1);
        glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
        // ⓪ 天空渐变（不写深度）
        glDisable(GL_DEPTH_TEST); glDisable(GL_BLEND); glDepthMask(GL_FALSE);
        glUseProgram(sky);
        glUniform3fv(U1(sky, "uBase"), 1, s.base); glUniform3fv(U1(sky, "uCore"), 1, s.core);
        glUniform1f(U1(sky, "uHor"), .62f - pitchOff * .5f); glUniform1f(U1(sky, "uPunch"), std::min(1.f, punch) * .3f);
        glBindVertexArray(skyVao);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        glDepthMask(GL_TRUE);

        // ① 星空（在地形后面，加性混合）
        // 自转角的 cos/sin 传给着色器，在 GPU 里绕 Y 轴旋转整个场景
        float rc = std::cos(yaw), rs = std::sin(yaw);
        // 封面模式不自转，只用手势累计的角度
        const float ry = md == 3 ? yawUser : yaw;
        for (int i = 0; i < NSTAR; ++i) {
            const Star &st = stars[i];
            // 星星按各自相位明暗闪烁
            float b = (.35f + .45f * std::sin(t * (.6f + st.ph) + st.ph * 40)) * .7f;
            float x = rc * st.x + rs * st.z, z = -rs * st.x + rc * st.z;
            float *d = &pdata[i * 7];
            d[0] = x; d[1] = st.y; d[2] = z; d[3] = st.s;
            d[4] = b * (.6f + s.core[0] * .4f); d[5] = b * (.6f + s.core[1] * .4f); d[6] = b * (.7f + s.core[2] * .3f);
        }
        glEnable(GL_DEPTH_TEST); glEnable(GL_BLEND); glDepthMask(GL_FALSE); glBlendFunc(GL_ONE, GL_ONE);
        glUseProgram(pts);
        glUniformMatrix4fv(U1(pts, "uVP"), 1, GL_FALSE, VP.m);
        glUniform1f(U1(pts, "uPx"), SH / (2 * std::tan(25.f * 3.14159f / 180)));
        glBindVertexArray(pvao); glBindBuffer(GL_ARRAY_BUFFER, pvb);
        // 星点位置每帧在 CPU 更新后整块上传
        glBufferSubData(GL_ARRAY_BUFFER, 0, pdata.size() * 4, pdata.data());
        glDrawArrays(GL_POINTS, 0, NSTAR);

        float pn = std::min(1.f, punch) * .5f;   // 节拍只是点缀，主要起伏交给频段
        if (md != 0) {
            // ② 粒子视觉：加性混合、不写深度
            float hiC[3];
            for (int i = 0; i < 3; ++i) hiC[i] = s.core[i] * .6f + .4f;
            glDisable(GL_DEPTH_TEST);
            glUseProgram(pv);
            glUniformMatrix4fv(U1(pv, "uVP"), 1, GL_FALSE, VP.m);
            glUniform1f(U1(pv, "uPx"), SH / (2 * std::tan(25.f * 3.14159f / 180)));
            glUniform1f(U1(pv, "uT"), t); glUniform1i(U1(pv, "uMode"), md);
            glUniform1f(U1(pv, "uBass"), sm[0] * .5f + sm[1] * .5f); glUniform1f(U1(pv, "uMid"), (sm[2] + sm[3]) * .5f);
            glUniform1f(U1(pv, "uHi"), (sm[4] + sm[5]) * .5f); glUniform1f(U1(pv, "uPunch"), pn);
            glUniform1f(U1(pv, "uRootC"), std::cos(ry)); glUniform1f(U1(pv, "uRootS"), std::sin(ry));
            glUniform3fv(U1(pv, "uCore"), 1, s.core); glUniform3fv(U1(pv, "uWarm"), 1, s.warm);
            glUniform3fv(U1(pv, "uHiC"), 1, hiC);
            glUniform1f(U1(pv, "uHasCover"), hasCover ? 1.f : 0.f);
            glActiveTexture(GL_TEXTURE0); glBindTexture(GL_TEXTURE_2D, coverTex);
            glUniform1i(U1(pv, "uCover"), 0);
            glBindVertexArray(skyVao);
            glDrawArrays(GL_POINTS, 0, CV * CV);
        } else {
        // ② 地形
        glDepthMask(GL_TRUE); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
        glUseProgram(ter);
        glUniformMatrix4fv(U1(ter, "uVP"), 1, GL_FALSE, VP.m);
        glUniform1f(U1(ter, "uS"), CS); glUniform1f(U1(ter, "uT"), t);
        glUniform1f(U1(ter, "uRootC"), rc); glUniform1f(U1(ter, "uRootS"), rs);
        // 起伏主要交给频段；节拍只在中心轻轻加一点，冲击感交给光圈
        glUniform1f(U1(ter, "uSub"), sm[0] * .85f + pn * .15f); glUniform1f(U1(ter, "uBass"), sm[1] * .85f + pn * .1f);
        glUniform1f(U1(ter, "uLM"), sm[2]); glUniform1f(U1(ter, "uMid"), sm[3]); glUniform1f(U1(ter, "uHM"), sm[4]);
        // 整体能量：8 个频段求和（传 /7 给着色器作为平均）
        float en = 0; for (float v : sm) en += v;
        glUniform1f(U1(ter, "uEn"), en / 7); glUniform1f(U1(ter, "uPres"), sm[5]); glUniform1f(U1(ter, "uAir"), sm[7]);
        float edge[3], hi[3], base2[3];
        for (int i = 0; i < 3; ++i) {
            // 地形配色：边缘色偏向底色、高光色向白色提亮、第二底色略带高光
            edge[i] = s.core[i] * .65f + s.base[i] * .35f;
            hi[i] = s.core[i] * .6f + .4f;
            base2[i] = s.base[i] * .8f + hi[i] * .2f * .3f;
        }
        glUniform3fv(U1(ter, "uBase1"), 1, s.base); glUniform3fv(U1(ter, "uBase2"), 1, base2);
        glUniform3fv(U1(ter, "uCore"), 1, s.core); glUniform3fv(U1(ter, "uEdge"), 1, edge);
        glUniform3fv(U1(ter, "uWarm"), 1, s.warm); glUniform3fv(U1(ter, "uHi"), 1, hi);
        glUniform4fv(U1(ter, "uRip"), NRIP, rip);
        glBindVertexArray(vao);
        // 一次绘制调用画出 NV 根方柱
        glDrawArraysInstanced(GL_TRIANGLES, 0, cubeVerts, NV);
        }

        // ②½ 场景歌词：新蒙版到了就换槽；画进场景缓冲，后面的泛光会让字自然发光
        if (g_lyrVer.load() != lyrVer) {
            std::lock_guard<std::mutex> lk(g_mu);
            lyrVer = g_lyrVer.load();
            if (g_lyr.w > 0 && g_lyr.a.size() == static_cast<size_t>(g_lyr.w * g_lyr.h)) {
                // 新蒙版放进另一个槽，旧槽开始淡出
                int nx = 1 - lyrCur;
                glBindTexture(GL_TEXTURE_2D, lyrTex[nx]);
                glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
                glTexImage2D(GL_TEXTURE_2D, 0, GL_R8, g_lyr.w, g_lyr.h, 0, GL_RED, GL_UNSIGNED_BYTE, g_lyr.a.data());
                std::memcpy(slot[nx].cur, g_lyr.cur, sizeof(slot[nx].cur));
                slot[nx].aspect = static_cast<float>(g_lyr.h) / g_lyr.w;
                slot[nx].age = 0; slot[nx].on = true;
                slot[lyrCur].age = 0;              // 旧句开始淡出
                lyrCur = nx;
                lyrProgS = 0;
            } else {
                slot[lyrCur].age = 0; slot[lyrCur].on = false; slot[1 - lyrCur].on = false;
            }
        }
        // 逐字点亮的进度做指数平滑，避免 4Hz 更新造成跳动
        lyrProgS += (s.lyrProg - lyrProgS) * (1 - std::exp(-dt * 10));
        {
            // 新句淡入 0.55 秒、旧句淡出 0.4 秒
            const float IN = .55f, OUT = .4f;
            glDisable(GL_DEPTH_TEST); glEnable(GL_BLEND); glDepthMask(GL_FALSE);
            glBindVertexArray(skyVao);
            glUseProgram(lyrP);
            glUniform1f(U1(lyrP, "uT"), t); glUniform1f(U1(lyrP, "uKick"), pn);
            float base[3], hiL[3], glow[3];
            for (int i = 0; i < 3; ++i) {
                base[i] = (.72f + s.core[i] * .2f) * .82f;   // 未唱：偏白带一点主题色
                hiL[i] = 1.15f;                              // 已唱：亮白，交给泛光出辉光
                glow[i] = s.core[i];
            }
            glUniform3fv(U1(lyrP, "uBase"), 1, base); glUniform3fv(U1(lyrP, "uHi"), 1, hiL);
            glUniform3fv(U1(lyrP, "uGlow"), 1, glow);
            glActiveTexture(GL_TEXTURE0); glUniform1i(U1(lyrP, "uMap"), 0);
            // 每种视觉一套歌词布局：屏幕上的中心高度、半宽（NDC）、面板后仰角度
            //   地形：悬在地形上空、后仰较多，像浮在山丘上方；星球：在星球上方、稍后仰；
            //   丝绸：贴着绸面上空斜躺；封面：在封面画上方、几乎正对，不压住画面
            // 12-10 用户要歌词大一点、往下放（压住一部分图案没关系）：整体下移约 0.2（屏高 10%）
            const float CYN[4] = {.30f, .38f, .42f, .46f}, HWN[4] = {.95f, .92f, .95f, .88f};
            const float TILT[4] = {.34f, .18f, .30f, .08f};
            const float asp = static_cast<float>(W) / H, D = 10.f, F = 1.f / std::tan(20.f * 3.14159f / 180);
            const float hw = HWN[md] * asp * D / F;        // 面板半宽（世界单位），在 z=0 处恰好对应 HWN
            // 悬浮：缓慢左右摆、前后点头、上下浮动
            const float swayY = std::sin(t * .33f) * .07f, swayX = std::sin(t * .27f + 1.f) * .03f;
            const float bob = std::sin(t * .5f) * .05f;
            const M4 LP = Persp(40.f * 3.14159f / 180, asp, .1f, 100.f);
            glUniform1i(U1(lyrP, "uPass"), 0);
            for (int k = 0; k < 2; ++k) {
                int si = k == 0 ? 1 - lyrCur : lyrCur;    // 先画淡出的旧句，再画新句
                LyrSlot &L = slot[si];
                L.age += dt;
                float op, yo;
                if (si == lyrCur && L.on) {
                    // 淡入用三次缓出 1-(1-e)^3，同时从下方 0.06 的位置滑入
                    float e = std::min(1.f, L.age / IN); e = 1 - (1 - e) * (1 - e) * (1 - e);
                    op = e; yo = (1 - e) * -.06f;
                } else {
                    // 淡出：线性降到 0，同时向上飘 0.06
                    float e = std::min(1.f, L.age / OUT);
                    op = L.on || si != lyrCur ? 1 - e : 1 - e; yo = e * .06f;
                    if (e >= 1) continue;
                }
                if (op <= .01f) continue;
                // 面板的模型矩阵：放到对应高度 → 后仰 + 摆动；换句时整体上下滑一点
                const float ht = hw * 2 * L.aspect;         // 整张蒙版在面板上的高度
                const M4 MVP = Mul(LP, Mul(Tr(0, (CYN[md] + yo) * D / F + bob, -D), Mul(RotX(-TILT[md] + swayX + lyrPitch), RotY(swayY - lyrYaw))));
                glUniformMatrix4fv(U1(lyrP, "uMVP"), 1, GL_FALSE, MVP.m);
                glUniform4fv(U1(lyrP, "uCur"), 1, L.cur);
                glUniform1f(U1(lyrP, "uOp"), op);
                glUniform1f(U1(lyrP, "uProg"), si == lyrCur ? lyrProgS : 1.f);
                glBindTexture(GL_TEXTURE_2D, lyrTex[si]);
                // 画蒙版里 v0~v1 这一条，放在深度 z 处
                auto band = [&](float v0, float v1, float z) {
                    float q[4] = {-hw, ht * .5f - v1 * ht, hw, ht * .5f - v0 * ht}, uv[4] = {0, v0, 1, v1};
                    glUniform4fv(U1(lyrP, "uQuad"), 1, q); glUniform4fv(U1(lyrP, "uUV"), 1, uv);
                    glUniform1f(U1(lyrP, "uZ"), z);
                    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
                };
                const float cv0 = L.cur[2], cv1 = L.cur[3];
                // 暗晕（整张，靠后）
                glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
                glUniform1i(U1(lyrP, "uPass"), 1);
                band(0, 1, 0.f);
                glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);   // 预乘透明
                // 上下句退到后面一层，摆动时和当前句错开，出纵深
                glUniform1i(U1(lyrP, "uPass"), 0);
                band(0, cv0, -.12f);
                band(cv1, 1, -.12f);
                // 当前句的厚度：背后叠 5 层主题深色，越往后越淡
                glUniform1i(U1(lyrP, "uPass"), 2);
                for (int j = 5; j >= 1; --j) {
                    glUniform1f(U1(lyrP, "uOp"), op * (1.f - j * .12f));
                    band(cv0, cv1, -.035f * j);
                }
                glUniform1f(U1(lyrP, "uOp"), op);
                glUniform1i(U1(lyrP, "uPass"), 0);
                band(cv0, cv1, .0f);
                if (si == lyrCur) {
                    // 当前句周围的流动光点：把当前句四边投到屏幕上定位
                    float yTop = ht * .5f - cv0 * ht, yBot = ht * .5f - cv1 * ht, yMid = (yTop + yBot) * .5f, dum;
                    float rr[4], cyN, cyT;
                    Proj(MVP, -hw + L.cur[0] * 2 * hw, yMid, 0, rr[0], dum);
                    Proj(MVP, -hw + L.cur[1] * 2 * hw, yMid, 0, rr[2], dum);
                    Proj(MVP, 0, yMid, 0, dum, cyN);
                    Proj(MVP, 0, yTop, 0, dum, cyT);
                    rr[1] = cyN; rr[3] = cyN;
                    // chN：当前句半高的两倍（NDC），决定光点上下分布范围
                    float chN = (cyT - cyN) * 2;
                    float hiC[3];
                    for (int i = 0; i < 3; ++i) hiC[i] = s.core[i] * .5f + .5f;
                    glUseProgram(rivP);
                    glUniform4fv(U1(rivP, "uRect"), 1, rr);
                    glUniform1f(U1(rivP, "uT"), t); glUniform1f(U1(rivP, "uKick"), pn);
                    glUniform1f(U1(rivP, "uOp"), op); glUniform1f(U1(rivP, "uPx"), SH / 1400.f);
                    glUniform1f(U1(rivP, "uCy"), cyN); glUniform1f(U1(rivP, "uCh"), chN);
                    glUniform3fv(U1(rivP, "uCore"), 1, s.core); glUniform3fv(U1(rivP, "uHiC"), 1, hiC);
                    glBlendFunc(GL_ONE, GL_ONE);
                    glDrawArrays(GL_POINTS, 0, NRIVER);
                    glUseProgram(lyrP);
                }
            }
        }

        // ③ 后期：提亮部 → 两轮横竖模糊 → 合成到屏幕
        {
            glDisable(GL_DEPTH_TEST); glDisable(GL_BLEND); glDepthMask(GL_FALSE);
            glBindVertexArray(skyVao);
            glActiveTexture(GL_TEXTURE0);
            glBindFramebuffer(GL_FRAMEBUFFER, b1.fbo); glViewport(0, 0, b1.w, b1.h);
            glUseProgram(brightP);
            glBindTexture(GL_TEXTURE_2D, scene.tex);
            glUniform1i(U1(brightP, "uTex"), 0);
            glUniform2f(U1(brightP, "uTexel"), 1.f / SW, 1.f / SH);
            // 只有亮度超过 0.44 的部分才参与泛光
            glUniform1f(U1(brightP, "uThr"), .44f);
            glDrawArrays(GL_TRIANGLES, 0, 3);
            glUseProgram(blurP);
            glUniform1i(U1(blurP, "uTex"), 0);
            // 两轮「横向+纵向」模糊，第二轮步长加倍，扩大模糊半径
            for (int k = 1; k <= 2; ++k) {
                glBindFramebuffer(GL_FRAMEBUFFER, b2.fbo); glBindTexture(GL_TEXTURE_2D, b1.tex);
                glUniform2f(U1(blurP, "uDir"), k * 1.f / b1.w, 0);
                glDrawArrays(GL_TRIANGLES, 0, 3);
                glBindFramebuffer(GL_FRAMEBUFFER, b1.fbo); glBindTexture(GL_TEXTURE_2D, b2.tex);
                glUniform2f(U1(blurP, "uDir"), 0, k * 1.f / b1.h);
                glDrawArrays(GL_TRIANGLES, 0, 3);
            }
            glBindFramebuffer(GL_FRAMEBUFFER, 0); glViewport(0, 0, W, H);
            glUseProgram(compP);
            glActiveTexture(GL_TEXTURE0); glBindTexture(GL_TEXTURE_2D, scene.tex);
            glActiveTexture(GL_TEXTURE1); glBindTexture(GL_TEXTURE_2D, b1.tex);
            glUniform1i(U1(compP, "uScene"), 0); glUniform1i(U1(compP, "uBlur"), 1);
            float energy = 0; for (float v : sm) energy += v;
            // 泛光强度只随整体能量缓慢变化，不再每拍闪一下
            glUniform1f(U1(compP, "uBloom"), .7f + std::min(1.f, energy / 6) * .35f + pn * .15f);
            glUniform1f(U1(compP, "uPunch"), pn * .3f); glUniform1f(U1(compP, "uT"), t);
            glDrawArrays(GL_TRIANGLES, 0, 3);
            glActiveTexture(GL_TEXTURE0);
        }
        // 交换缓冲显示这一帧；失败时每 60 次才记一条日志，防刷屏
        if (!eglSwapBuffers(dpy, surf)) {
            static int swapFail = 0;
            if (swapFail++ % 60 == 0) LOGE("swap fail 0x%{public}x", eglGetError());
        }
        // 每 5 秒打一次帧率，验收流畅度用
        static int frames = 0;
        static auto fpsAt = now;
        ++frames;
        float span = std::chrono::duration<float>(now - fpsAt).count();
        if (span > 5.f) {
            LOGI("fps %{public}.1f", frames / span);
            frames = 0;
            fpsAt = now;
        }
    }
    eglMakeCurrent(dpy, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
    eglDestroySurface(dpy, surf);
    eglDestroyContext(dpy, ctx);
    LOGI("render thread exit");
}

// 停止渲染线程并等待退出
void Stop() {
    g_run.store(false);
    if (g_thread.joinable()) g_thread.join();
}

// ---------- XComponent 生命周期 ----------
// XComponent 的 surface 创建：保存窗口和尺寸，启动渲染线程（先 Stop 防止重复）
void OnCreated(OH_NativeXComponent *c, void *window) {
    uint64_t w = 0, h = 0;
    OH_NativeXComponent_GetXComponentSize(c, window, &w, &h);
    Stop();
    g_win = static_cast<OHNativeWindow *>(window);
    g_w.store(static_cast<int>(w)); g_h.store(static_cast<int>(h));
    g_run.store(true);
    g_thread = std::thread(RenderLoop);
    LOGI("surface %{public}llu x %{public}llu", static_cast<unsigned long long>(w), static_cast<unsigned long long>(h));
}
// surface 尺寸变化：只更新宽高，渲染线程下一帧会重建离屏目标
void OnChanged(OH_NativeXComponent *c, void *window) {
    uint64_t w = 0, h = 0;
    OH_NativeXComponent_GetXComponentSize(c, window, &w, &h);
    g_w.store(static_cast<int>(w)); g_h.store(static_cast<int>(h));
}
// surface 销毁：必须先停渲染线程再释放窗口指针
void OnDestroyed(OH_NativeXComponent *, void *) { Stop(); g_win = nullptr; }
void OnTouch(OH_NativeXComponent *, void *) {}
// 生命周期回调表：创建 / 变化 / 销毁 / 触摸（触摸交给 ArkTS 手势处理，这里留空）
OH_NativeXComponent_Callback g_cb = {OnCreated, OnChanged, OnDestroyed, OnTouch};

// ---------- 给 ArkTS 调的接口 ----------
// 取数字参数；NaN/无穷当 0（一个坏值会让整个场景的相机和地形全变成 NaN、画面消失）
float NumArg(napi_env env, napi_value v) {
    double d = 0; napi_get_value_double(env, v, &d);
    if (!std::isfinite(d)) { LOGE("non-finite arg"); return 0.f; }
    return static_cast<float>(d);
}

// setBands([8 个 0~1], playing)
napi_value SetBands(napi_env env, napi_callback_info info) {
    size_t argc = 2; napi_value argv[2];
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    std::lock_guard<std::mutex> lk(g_mu);
    for (uint32_t i = 0; i < 8; ++i) {
        napi_value e;
        if (napi_get_element(env, argv[0], i, &e) == napi_ok) g_sh.bands[i] = NumArg(env, e);
    }
    bool p = false; napi_get_value_bool(env, argv[1], &p); g_sh.playing = p;
    return nullptr;
}
// beat(强度 0~1)
napi_value Beat(napi_env env, napi_callback_info info) {
    size_t argc = 1; napi_value argv[1];
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    std::lock_guard<std::mutex> lk(g_mu);
    // 队列最多 8 个，防止界面卡住时节拍堆积
    if (g_sh.beats.size() < 8) g_sh.beats.push_back(NumArg(env, argv[0]));
    return nullptr;
}
// setPalette([core rgb, warm rgb, base rgb])
napi_value SetPalette(napi_env env, napi_callback_info info) {
    size_t argc = 1; napi_value argv[1];
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    float v[9];
    for (uint32_t i = 0; i < 9; ++i) { napi_value e; napi_get_element(env, argv[0], i, &e); v[i] = NumArg(env, e); }
    std::lock_guard<std::mutex> lk(g_mu);
    // 9 个数依次是 core / warm / base 三种颜色的 RGB（每种 3 个 float = 12 字节）
    std::memcpy(g_sh.core, v, 12); std::memcpy(g_sh.warm, v + 3, 12); std::memcpy(g_sh.base, v + 6, 12);
    return nullptr;
}
// setTempo(速度倍率)
napi_value SetTempo(napi_env env, napi_callback_info info) {
    size_t argc = 1; napi_value argv[1];
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    std::lock_guard<std::mutex> lk(g_mu);
    g_sh.tempo = std::min(1.5f, std::max(.5f, NumArg(env, argv[0])));
    return nullptr;
}
// drag(横向像素, 纵向像素)：约一屏宽转 45°
napi_value Drag(napi_env env, napi_callback_info info) {
    size_t argc = 2; napi_value argv[2];
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    std::lock_guard<std::mutex> lk(g_mu);
    g_sh.dragYaw += NumArg(env, argv[0]) * .002f;   // 手往左滑，场景跟着往左转
    g_sh.dragPitch += NumArg(env, argv[1]) * .0012f;
    return nullptr;
}
// setMode(0 地形 / 1 星球 / 2 丝绸 / 3 封面粒子)
napi_value SetMode(napi_env env, napi_callback_info info) {
    size_t argc = 1; napi_value argv[1];
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    std::lock_guard<std::mutex> lk(g_mu);
    g_sh.mode = static_cast<int>(NumArg(env, argv[0]));
    return nullptr;
}
// setCover(ArrayBuffer 96×96 RGBA，或空 ArrayBuffer 表示无封面)
napi_value SetCover(napi_env env, napi_callback_info info) {
    size_t argc = 1; napi_value argv[1];
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    void *data = nullptr; size_t len = 0;
    std::lock_guard<std::mutex> lk(g_mu);
    if (napi_get_arraybuffer_info(env, argv[0], &data, &len) == napi_ok && len == static_cast<size_t>(CV * CV * 4)) {
        const uint8_t *b = static_cast<const uint8_t *>(data);
        g_cover.assign(b, b + len);
    } else {
        g_cover.clear();
    }
    // 版本号加 1：渲染线程发现变化后才上传新纹理
    g_coverVer.fetch_add(1);
    return nullptr;
}
// setLyric(ArrayBuffer 单通道蒙版, 宽, 高, [u0,u1,v0,v1] 当前句范围)；空 ArrayBuffer 表示不显示歌词
napi_value SetLyric(napi_env env, napi_callback_info info) {
    size_t argc = 4; napi_value argv[4];
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    void *data = nullptr; size_t len = 0;
    int w = static_cast<int>(NumArg(env, argv[1])), h = static_cast<int>(NumArg(env, argv[2]));
    std::lock_guard<std::mutex> lk(g_mu);
    if (napi_get_arraybuffer_info(env, argv[0], &data, &len) == napi_ok && w > 0 && h > 0 &&
        len == static_cast<size_t>(w * h)) {
        const uint8_t *b = static_cast<const uint8_t *>(data);
        g_lyr.a.assign(b, b + len); g_lyr.w = w; g_lyr.h = h;
        for (uint32_t i = 0; i < 4; ++i) { napi_value e; napi_get_element(env, argv[3], i, &e); g_lyr.cur[i] = NumArg(env, e); }
    } else {
        g_lyr.a.clear(); g_lyr.w = 0; g_lyr.h = 0;
    }
    // 同上：歌词蒙版换了，渲染线程下一帧换槽
    g_lyrVer.fetch_add(1);
    return nullptr;
}
// setLyricProgress(0~1)
napi_value SetLyricProgress(napi_env env, napi_callback_info info) {
    size_t argc = 1; napi_value argv[1];
    napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr);
    std::lock_guard<std::mutex> lk(g_mu);
    g_sh.lyrProg = NumArg(env, argv[0]);
    return nullptr;
}
}  // namespace

static napi_value Init(napi_env env, napi_value exports) {
    // 导出给 ArkTS 的函数表（ArkTS 侧见 libvisual 的类型声明）
    napi_property_descriptor desc[] = {
        {"setBands", nullptr, SetBands, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"beat", nullptr, Beat, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setPalette", nullptr, SetPalette, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"drag", nullptr, Drag, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setMode", nullptr, SetMode, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setCover", nullptr, SetCover, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setLyric", nullptr, SetLyric, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setLyricProgress", nullptr, SetLyricProgress, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setTempo", nullptr, SetTempo, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    // XComponent 加载本库时 exports 上带着原生组件对象，挂上生命周期回调
    // 这个 so 同时作为 XComponent 的库加载：exports 上带着原生组件对象
    napi_value xc = nullptr;
    if (napi_get_named_property(env, exports, OH_NATIVE_XCOMPONENT_OBJ, &xc) == napi_ok && xc != nullptr) {
        OH_NativeXComponent *nc = nullptr;
        if (napi_unwrap(env, xc, reinterpret_cast<void **>(&nc)) == napi_ok && nc != nullptr) {
            OH_NativeXComponent_RegisterCallback(nc, &g_cb);
        }
    }
    return exports;
}

// 模块名 "visual" 对应 XComponent 的 libraryname
static napi_module g_module = {1, 0, nullptr, Init, "visual", nullptr, {0}};
extern "C" __attribute__((constructor)) void RegisterVisual() { napi_module_register(&g_module); }
