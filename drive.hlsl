cbuffer Camera:register(b0){float W,H,T,weight;float2 jitter;float frame,seed;float distanceM, lane,phase,pace;float2 look;float2 pad;}
Texture2D sky:register(t0),  verge:register(t2), road:register(t3), wall:register(t4),pines:register(t5),houses:register(t6),film:register(t7);
SamplerState edge:register(s0),tile:register(s1);
float4 quad(uint i:SV_VertexID):SV_Position{return float4((i==2?3:-1),(i==1?3:-1),0,1);}
float sq(float x){return x*x;}
float gauss(float x){return exp(-x*x);}
float hash(float2 p){
 float3 a=frac(p.xyx*float3(.1031,.11369,.13787));a+=dot(a,a.yzx+19.19);return frac((a.x+a.y)*a.z);
}
float noise(float2 p){
 float2 f=frac(p),i=floor(p);f=f*f*(3-2*f);
 return lerp(lerp(hash(i),hash(i+float2(1,0)),f.x),lerp(hash(i+float2(0,1)),hash(i+1),f.x),f.y);
}
// A continuous road spline of four circular-arc approximations, metres.
float center(float z){return .00019*sq(z)-.068*z+.00126*sq(max(0,z-28))-.00123*sq(max(0,z-75))+.0028*sq(max(0,z-137));}
float grad(float z){return .00038*z-.068+.00252*max(0,z-28)-.00246*max(0,z-75)+.0056*max(0,z-137);}
static const float3 amber=float3(1,.56,.205);
float3 haze(float3 rgb,float z){return lerp(rgb,float3(.68,.58,.52),1-exp(-z*.0015));}
float intersectArc(float slope,float origin,float offset,float anchor,float extent,float b){
 float a=slope-grad(anchor),c=origin+anchor*slope-center(anchor)-offset;
 float disc=a*a+4*b*c;
 if(disc<0)return 1e4;
 float2 z=(a+float2(-1,1)*sqrt(disc))/(2*b);
 if(z.x>=0&&z.x<extent)return z.x+anchor;
 if(z.y>=0&&z.y<extent)return z.y+anchor;
 return 1e4;
}
float crossing(float slope,float offset,float z0){
 float origin=center(z0)-slope*z0;
 float a=intersectArc(slope,origin,offset,min(28,z0),max(28-z0,0),.00019);
 if(a<9999)return a-z0;
 a=intersectArc(slope,origin,offset,max(28,min(75,z0)),max(0,75-max(28,z0)),.00145);
 if(a<9999)return a-z0;
 a=intersectArc(slope,origin,offset,max(75,z0),137-max(75,z0),.00022);
 if(a<9999)return a-z0;
 return intersectArc(slope,origin,offset,137,200,.00302)-z0;
}
// Cutout foliage at independent world positions with per-tree vertical scales
float4 chroma(float3 tex){
 float a=saturate(1.035-1.075*(min(tex.g,tex.b)-tex.r));
 float3 c=max(0,tex-(1-a)*float3(0,.99,1));
 c.gb=min(c.gb,c.rr*1.46+.032*a);
 return float4(c,a);
}
// Occlusion of the finite solar disc by the two backlit pines
float pineAlpha(float x,float z,float y,float2 sun,float u,float side,float height,int species,float lod){
 if(u<=z)return 0;
 float h=y+sun.y*(u-z);
 float sx=x+sun.x*(u-z)-center(u)-side;
 float2 px=float2(sx,height-h)*809/height;
 px.x+=species==1?890:1530;
 float split=lerp(1300,1000,saturate((px.y-385)/190));
 if(h<0||h>height||px.x<(species==1?645:split)||px.x>(species==1?split:1942))return 0;
 return chroma(pines.SampleLevel(edge,px/float2(1942,809),lod).rgb).a;
}
float directSun(float x,float z,float y,float2 sun,float blur){
 if(z>22.5)return 1;
 return (1-pineAlpha(x,z,y,sun,22.5,-6.2,5.3,1,blur))*(1-pineAlpha(x,z,y,sun,18,-7.5,5.7,2,blur));
}
float3 pine(float3 col,float3 ray,float z0,float eye,float u,float offset,float height,int species,float shade){
 float z=u-z0;
 if(z<.15)return col;
 float x=ray.x*z+center(z0)+lane-center(u)-offset;
 float h=eye+ray.y*z;
 float2 px=float2(x,height-h)*809/height;
 px.x+=species==0?505:species==1?890:1530;
 float split=(px.y<385?1300:lerp(1300,1000,saturate((px.y-385)/190)));
 if(px.y<0||px.y>806||px.x<(species==0?0:species==1?645:split)||px.x>(species==0?645:species==1?split:1942))return col;
 float4 p=chroma(pines.SampleLevel(edge,px/float2(1942,809),max(0,log2(z*875/(W*height)))).rgb);
 float3 rgb=p.rgb*shade*float3(.94,.87,.83);
 return col*(1-p.a)+lerp(rgb,float3(.64,.57,.51)*p.a,1-exp(-z*.0019));
}
float3 forest(float3 c,float3 ray,float z0,float eye){
 [loop]for(int i=21;i>=0;i--){
 float u=14+i*9.36+4*hash(float2(45,i));
 float dx=7.85+hash(float2(i,75))*7;
 float ht=4.2+3.8*hash(float2(23,i));
 if(i==4||i==5||i==11||i==12||i==13||i==14)continue;
 c=pine(c,ray,z0,eye,u,dx,ht,(uint(i)+1u)%3u,.67+.21*hash(float2(i,4)));
 }
 c=pine(c,ray,z0,eye,22.5,-6.2,5.3,1,.50);
 c=pine(c,ray,z0,eye,18,-7.5,5.7,2,.54);
 return c;
}
float3 stones(float3 col,float3 ray,float z0,float eye,float side,float size){
 if(side*(ray.x-grad(z0))<0 && abs(ray.x-grad(z0))>.076)return col; float z=crossing(ray.x,side-lane,z0);
 if(z<1||z>220)return col;
 float u=z+z0;
 float h=eye+ray.y*z;
 float amp=size*(.94+.12*noise(float2(u*.7,2.61))+.06*sin(u*.23));
 if(h>amp||h<-.035)return col;
 float2 tex=float2(frac((u+.076*sin(u*1.9))/(size*3.2)),saturate(1-h/amp));
 float4 p=chroma(wall.SampleLevel(edge,tex,max(0,log2(z*740/(W*size))-.8)).rgb);
 return col*(1-p.a)+haze(p.rgb*(.43+.52*h/amp)*float3(1,.9,.84),z)*p.a;
}
float3 plants(float3 col,float3 ray,float z0,float eye,float side,float size,float period,float shift){
 if(side*(ray.x-grad(z0))<0 && abs(ray.x-grad(z0))>.076)return col; float z=crossing(ray.x,side-lane,z0);
 if(z<1||z>240||(side<0&&ray.x>grad(z0)+.147))return col;
 float h=eye+ray.y*z;
 float u=z+z0;
 float amp=size*(.74+.25*sin(.23*u+shift)+.16*sin(.58*u)+.24*noise(float2(u*.77,shift)));
 if(h>amp||h<-.06)return col;
 float v=1-h/amp;
 float2 tex=float2(frac((u+.04*sin(u*2+T*2)*sq(1-v))/period+shift),saturate(v));
 float3 veg=verge.SampleLevel(edge,tex,max(0,log2(z*720/(W*size))-.8)).rgb;
 float key=1-chroma(veg).a;
 float3 c=saturate((veg-key*float3(0,.98,.99))/max(.01,1-key));
 c.gb=min(c.gb,c.rr*1.42+.03);return lerp(col,haze(c*float3(.83,.71,.62)*(.57+.43*(1-v)),z),1-key);
}
float skyX(float x){
 float u=.5+x*.59-.052*smoothstep(.05,.525,-x);
 return u<.104?.104/(1+(.104-u)*9.615):u;
}
// Angular background. Use rock-space ridges and high frequencies only
// where the low-frequency image contains the volcanic relief.
float3 landscape(float2 uv){
 float3 rgb=sky.SampleLevel(edge,uv,0).rgb;
 if(uv.x<.335||uv.y<.37||uv.y>.69)return rgb;
 float3 lo=sky.SampleLevel(edge,uv,1.5).rgb;
 float strength=smoothstep(.003,.11,length(lo-rgb))*.7+.3;
 float rock=smoothstep(.335,.432,uv.x)*smoothstep(.38,.48,uv.y)*(1-smoothstep(.66,.69,uv.y));
 rock*=1-smoothstep(.38,.65,lo.b);
 float2 stone=uv*float2(1942,809);
 float2 slope=stone-float2(-.31,.0)*stone.y;
 float cracks=noise(slope*float2(.68,.21)+noise(stone*.24)*1.6);
 float fleck=noise(stone*1.42)+.55*noise(stone*2.29)-.775;
 float ridges=(cracks-.5)*.085+fleck*.135;
 return saturate(rgb+rock*strength*((rgb-lo)*.28+ridges*(.41+rgb)));
}
// Small gulls circling over the bay, projected using metric wingspans.
float3 gull(float3 c,float3 ray,float z0,float3 pos,float phase){
 float z=pos.z-z0-fmod(T,30)*6.8;
 float2 p=ray.xy*z+float2(center(z0)+lane,1.39)-pos.xy;
 p.x+=fmod(T,30)*5.8;
 p.y+=sin(T*1.2+phase)*.69+.45*fmod(T,30);
 if(any(abs(p)>1.4))return c;
 float bank=sin(T*1.42+phase)*.52+.24;
 float2 v=float2(p.x*cos(bank)+p.y*sin(bank),p.y*cos(bank)-p.x*sin(bank));
 float beat=saturate(1.86*sin(T*1.8+phase))*.39*sin(19*T+phase*4.5);
 float a=abs(v.x)/.81;
 float wing=.15*sin(a*3.8)+beat*pow(a,1.65);
 float lineWidth=.063*(1-a*a)+.014;
 if((abs(v.y-wing)<lineWidth&&a<1)||dot(v*float2(5,12),v*float2(5,12))<1)return haze(float3(.14,.115,.11),z);
 return c;
}
float3 bay(float3 c,float3 ray,float z0){
 if(ray.y<.014||ray.y>.23||ray.x>.09)return c;
 c=gull(c,ray,z0,float3(-29,23,294),.14);
 c=gull(c,ray,z0,float3(-24,26,316),.67);
 c=gull(c,ray,z0,float3(-19,23,302),2.0);
 c=gull(c,ray,z0,float3(-9,28,348),4.6);
 c=gull(c,ray,z0,float3(-5,26,355),5.4);
 return c;
}
// Village houses are ray-intersected on both visible sides.
float3 homes(float3 c,float3 ray,float z0,float eye,float side){
 float ox=center(z0)+lane;
 [loop]for(int i=11;i>=0;i--){
  float id=floor(z0/12)+i;
  float u=id*12+(side>0?4:9);
  float rnd=hash(float2(id,side));
  if((side<0 && (rnd<.49||u<23))||(side>0&&rnd<.19&&u>23)||u>173)continue;
  float halfWidth=3.15+rnd*1.18;
  float depth=6.6;
  float dz=u-z0;
  float edgeX=side*(3.6+2.2*hash(float2(id,side*9)));
  float sx=side*(ox-center(u)+grad(u)*dz-edgeX);
  float dx=side*(ray.x-grad(u));
  float tFront=-sx/dx,tEnd=dz-halfWidth;
  float t=max(tFront,tEnd);
  if(dx<=0||t<.1||t>dz+halfWidth||t>112)continue;
  float x=sx+dx*t;
  if(x>depth)continue;
  float sideUV= tEnd>tFront?x/depth:.5+(t-dz)/(2*halfWidth);
  float h=eye+ray.y*t;
  float ht=3.55+1.1*hash(float2(82,u));
  if(h>ht||h<0)continue;
  float kind=floor(3*hash(float2(id+23,side)));
  float tx=kind==0?lerp(34,580,sideUV):kind==1?lerp(758,1425,sideUV):lerp(1618,2147,sideUV);
  float top=.69+.31*saturate(min(sideUV,1-sideUV)*3.1);
  if(h/ht>top)continue;
  float2 uv=float2(tx/2172,(699-410*h/ht)/724);
  float3 rgb=houses.SampleLevel(edge,uv,max(0,log2(108*t/W))).rgb;
  if(rgb.g>max(rgb.r,rgb.b)+.23)continue;
  rgb.g=min(rgb.g,max(rgb.r,rgb.b)+.04);
  rgb*=tEnd>tFront?float3(.53,.59,.69):side>0?float3(1,.92,.8):float3(.49,.55,.63);
  c=haze(rgb*(.8+.2*rnd),t);
 }
 return c;
}
float3 village(float3 c,float3 ray,float z0,float eye){
 float z=eye/max(.0001,-ray.y);
 float u=z+z0;
 float x=ray.x*z+center(z0)+lane-center(u);
 if(z<260){
  float2 p=float2(x,u);
  float grit=road.SampleLevel(tile,p*.26,max(0,log2(320*z/W))).r;
  float damp=noise(p*.64)*.6+.4*noise(p*3);
  float3 ground=float3(.28,.266,.25)*(.36+1.96*grit)*(.8+.4*damp);
  float shade=smoothstep(.04,.28,abs(frac((u+1.7*x)/12)-.5));
  ground*=lerp(float3(1.56,1.13,.72),float3(.72,.81,.94),shade);
  float seam=abs(x-.27*sin(u*.56)-.3*noise(float2(u*.73,2)));
  ground*=1-.37*gauss(seam*42)*smoothstep(.32,.64,noise(float2(u*.6,1)));
  float gutter=abs(abs(x)-2.06);
  if(gutter<.18)ground*=1.3-.66*step(.89,frac(u*1.5))-.38*step(.16,gutter);
  if(gutter<.14&&frac(u/8)<.067)ground*=.24+.58*step(.68,frac(u*27));
  float3 light=sky.SampleLevel(edge,float2(skyX(ray.x),.678+ray.y*1.42),4).rgb;
  ground=lerp(ground,light,.185*smoothstep(.35,.75,damp)*exp(ray.y*3));
  ground*=1-.63*smoothstep(1.87,2.51,abs(x));
  if(abs(x)>2.52)ground=float3(.18,.205,.092)*(.62+.53*noise(p*.6)+.4*noise(p*3)); c=haze(ground,z);
 }
 float vegetation=.006+.009*noise(float2(ray.x*48,3))+.008*noise(float2(ray.x*177,4)); if(ray.y<vegetation && z>30 && abs(x)>2.6) c=lerp(c,float3(.18,.215,.114)*(.66+.46*noise(float2(ray.x*151,ray.y*291))),smoothstep(30,60,z)); c=plants(c,ray,z0,eye,-7.4,2.8,12.6,1.2); c=plants(c,ray,z0,eye,7.4,2.8,12.6,1.2); c=forest(c,ray,z0,eye);
 c=pine(c,ray,z0,eye,40,-10,6.5,0,.65); c=pine(c,ray,z0,eye,78,-7,5.9,1,.62); c=pine(c,ray,z0,eye,114,-11,7.8,2,.54); c=homes(c,ray,z0,eye,-1);
 c=homes(c,ray,z0,eye,1);
 [unroll]for(int s=-1;s<=1;s+=2){
  c=plants(c,ray,z0,eye,3.22*s,2.25,8.9,s*.412);
  c=stones(c,ray,z0,eye,2.51*s,1.47+.14*s);
  c=plants(c,ray,z0,eye,2.27*s,.46,3.17,s*.25);
 }
 return c;
}
float3 exterior(float3 ray,float z0,float eye,float2 sun){
 float scale=1-(z0-45)/1200;
 float2 uv=float2(skyX(ray.x),.678-ray.y*1.416);
 float mask=smoothstep(.28,.46,uv.x);
 uv=lerp(uv,float2(.5+ray.x*.59*scale+(center(z0)+lane)*.00049,.678-ray.y*1.416*scale),mask);
 float3 c=bay(landscape(uv),ray,z0);
 return village(c,ray,z0,eye);
}
// Anamorphic lens: elliptical internal images, coating dispersion, barrel veil
float3 optics(float3 c,float2 q,float2 sunLens,float light,float2 win){
 float2 diff=q-sunLens;
 float r=length(diff);
 float streak=exp(-abs(diff.y)*635)*exp(-abs(diff.x)*3.1);
 float secondary=exp(-abs(diff.y-.0018)*182)*exp(-abs(diff.x)*5.1);
 float3 flare=float3(.18,.51,1)*streak*.61+float3(.13,.36,.67)*secondary*.27;
 flare+=float3(1,.57,.22)*(.148*exp(-r*6)+.28*exp(-r*32));
 float2 a=(q+sunLens*.83)*float2(1.72,1);
 float fall=length(a);
 flare+=float3(.18,.54,.72)*(.098*gauss(fall*16)+.024*gauss((fall-.064)*220));
 flare+=float3(.62,.18,.045)*gauss(length((q+1.24*sunLens)*float2(1.62,1))*11)*.115;
 flare+=float3(.33,.56,.47)*gauss(length((q+.49*sunLens)*float2(1.62,1))*52)*.069;
 flare+=float3(.08,.19,.29)*gauss(length((q-.37*sunLens)*float2(1.62,1))*30)*.105;
 return c+flare*light;
}
float4 render(float4 pixel:SV_Position):SV_Target{
 float2 uv=(pixel.xy+jitter)/float2(W,H);
 float z0=distanceM;
 float pitch=look.y+.0034*sin(2*phase-.45)*pace;
 float roll=.005*sin(phase)*pace;
 float yaw=grad(z0)-.042+.0045*sin(phase+.5)*pace+look.x;
 float eye=1.64-.027*cos(2*phase)*pace;
 float2 q=(uv-float2(.5,.438))*float2(1.41,-.793125);
 q+=float2(-q.y,q.x)*roll;q.y+=pitch;
 q*=1+.031*dot(q,q);
 float3 ray=float3((q.x+yaw),q.y,1-yaw*q.x);ray/=ray.z;
 float2 sun=float2((243./1942-.448)/.59,(.678-512./809)/1.416);
 float2 d=ray.xy-sun;
 float3 c=exterior(ray,z0,eye,sun);
 float2 lensSun=float2((sun.x-yaw)/(1+sun.x*yaw),sun.y*(1+yaw*yaw)/(1+sun.x*yaw));
 float visibility=smoothstep(1.01,1.8,homes(float3(2,2,2),float3(sun,1),z0,eye,-1).r); float light=visibility*smoothstep(.007,.029,sun.y)*directSun(center(z0)+lane,z0,eye,sun+.015*jitter,2.9);
 c=optics(c,q,lensSun,light,uv);
 return float4(c*c*weight,weight);
}
// Spectral falloff, multi-radius halation and dither in display space
float4 develop(float4 p:SV_Position):SV_Target{
 float2 uv=p.xy/float2(W,H);
 float2 v=uv-.5;
 float2 ca=v*float2(.00135,.00071)*dot(v,v)*2.8;
 float3 rgb=film.SampleLevel(edge,uv,0).rgb;
 rgb.r=film.SampleLevel(edge,uv+ca,0).r;
 rgb.b=film.SampleLevel(edge,uv-ca,0).b;
 float mip=log2(W/1920.);
 float3 small=film.SampleLevel(edge,uv,1.28+mip).rgb;
 float3 glow=film.SampleLevel(edge,uv,3.5+mip).rgb;
 float3 wide=film.SampleLevel(edge,uv,5.7+mip).rgb;
 rgb+=.084*(rgb-small);
 float3 bloom=max(0,glow-.50)*.085+max(0,wide-.38)*.046;
 rgb+=bloom*float3(1,.54,.30);
 float3 c=sqrt(max(0,rgb));
 c=lerp(c,c*c*(3-2*c),.098);
 float luma=dot(c,float3(.26,.65,.09));
 c=lerp(luma.xxx,c,.934);
 c+=float3(.007,.018,.031)*gauss(luma*3.1);
 c*=1-.49*dot(v,v);
 float grain=hash(p.xy+frame*5.364)+hash(p.yx-frame*7.81+42)-1;
 c+=.015*grain*(.48+.52*gauss((luma-.46)*2.4));
 return float4(c,1);
}






