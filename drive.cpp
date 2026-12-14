// Seongsan | Direct3D 11 real-time drive. Run from project root.
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#define CHECK(x) do{ HRESULT code=(x);if(FAILED(code)){fprintf(stderr,"line %d: %08lx\n",__LINE__,code);exit(1);} }while(0)
ID3D11Device *dev;
ID3D11DeviceContext *ctx;
char *shader; unsigned shaderSize; FILE *pack; ID3DBlob *compile(const char *entry,const char *profile){
 ID3DBlob *out=0,*err=0;
 HRESULT hr=D3DCompile(shader,shaderSize,"drive.hlsl",nullptr,D3D_COMPILE_STANDARD_FILE_INCLUDE,entry,profile,D3DCOMPILE_OPTIMIZATION_LEVEL3,0,&out,&err);
 if(err){fprintf(stderr,"%s\n",(char*)err->GetBufferPointer());err->Release();}
 CHECK(hr);return out;
}
ID3D11PixelShader *pixel(const char *name){
 auto b=compile(name,"ps_5_0"); ID3D11PixelShader *ps;
 CHECK(dev->CreatePixelShader(b->GetBufferPointer(),b->GetBufferSize(),0,&ps));b->Release();return ps;
}
struct Surface{
 ID3D11Texture2D *im=nullptr;
 ID3D11ShaderResourceView *srv=nullptr;
 ID3D11RenderTargetView *rtv=nullptr;
 Surface(int w,int h,DXGI_FORMAT fmt,bool staging=false,bool mip=false){
 D3D11_TEXTURE2D_DESC t={};t.Width=w;t.Height=h;t.MipLevels=mip?0:1;t.ArraySize=1;t.Format=fmt;t.SampleDesc.Count=1;
 t.Usage=staging?D3D11_USAGE_STAGING:D3D11_USAGE_DEFAULT;
 t.BindFlags=staging?0:D3D11_BIND_RENDER_TARGET|D3D11_BIND_SHADER_RESOURCE;
 t.CPUAccessFlags=staging?D3D11_CPU_ACCESS_READ:0;t.MiscFlags=mip?D3D11_RESOURCE_MISC_GENERATE_MIPS:0;
 CHECK(dev->CreateTexture2D(&t,0,&im));
 if(!staging){CHECK(dev->CreateShaderResourceView(im,0,&srv));CHECK(dev->CreateRenderTargetView(im,0,&rtv));}
 }
};


void load(int slot,const char*,int w,int h){
 auto data=(unsigned char*)malloc(4*w*h);
 if(!data||fread(data,4,w*h,pack)!=size_t(w*h))exit(2);
 Surface s(w,h,DXGI_FORMAT_R8G8B8A8_UNORM,false,true);
 ctx->UpdateSubresource(s.im,0,0,data,w*4,0);free(data);ctx->GenerateMips(s.srv);
 ctx->PSSetShaderResources(slot,1,&s.srv);
}
struct Params{float w,h,time,weight,jx,jy,frame,seed,z,lane,phase,pace,pan,tilt,pad0,pad1;};
struct Walker {
 float z=19,x=.13f,vx=0,vz=0,phase=0,pace=0;
 void step(float dt,int forward,int side,bool fast){
  float norm=fmaxf(1,hypotf(forward,side));
  float rate=(fast?2.42f:1.48f)/norm;
  float smooth=1-expf(-14*dt);
  vx+=(side*rate-vx)*smooth;
  vz+=(forward*rate-vz)*smooth;
  float oldX=x,oldZ=z;
  x=fminf(1.85f,fmaxf(-1.85f,x+vx*dt));
  z=fminf(120,fmaxf(0,z+vz*dt));
  float ds=hypotf(x-oldX,z-oldZ);
  phase+=ds*3.14159265f/(fast?.84f:.755f);
  pace+=(fminf(1,ds/fmaxf(.00001f,dt*1.48f))-pace)*smooth;
 }
};
float pan=0,tilt=0;
int mx,my;
bool paused=false,full=false,keys[256];RECT prior;
const DWORD style=WS_OVERLAPPED|WS_CAPTION|WS_SYSMENU|WS_MINIMIZEBOX;
LRESULT CALLBACK proc(HWND hwnd,UINT msg,WPARAM key,LPARAM l){
  if(msg==WM_LBUTTONDOWN){SetCapture(hwnd);mx=short(LOWORD(l));my=short(HIWORD(l));}
 if(msg==WM_LBUTTONUP)ReleaseCapture();
 if(msg==WM_MOUSEMOVE && GetCapture()==hwnd){
  int x=short(LOWORD(l)),y=short(HIWORD(l));
  pan=fmaxf(-.225f,fminf(.225f,pan+(x-mx)*.0011f));
  tilt=fmaxf(-.24f,fminf(.055f,tilt-(y-my)*.0011f));mx=x;my=y;
 }
 if(msg==WM_RBUTTONDOWN)pan=tilt=0;
 if(msg==WM_DESTROY){PostQuitMessage(0);return 0;}
 if(msg==WM_KILLFOCUS){memset(keys,0,sizeof(keys));paused=true;}
 if(msg==WM_SETFOCUS)paused=false;
 if(msg==WM_KEYUP&&key<256)keys[key]=false;
 if(msg==WM_KEYDOWN&&key<256){
  keys[key]=true;
  if(l&(1<<30))return 0;
  if(key==VK_ESCAPE){DestroyWindow(hwnd);return 0;}
  if(key=='P')paused=!paused;
  if(key==VK_F11){
   full=!full;RECT r;
   if(full){GetWindowRect(hwnd,&prior);MONITORINFO m={sizeof(m)};GetMonitorInfo(MonitorFromWindow(hwnd,MONITOR_DEFAULTTONEAREST),&m);r=m.rcMonitor;}
   else r=prior;
   SetWindowLong(hwnd,GWL_STYLE,full?WS_POPUP|WS_VISIBLE:style|WS_VISIBLE);
   SetWindowPos(hwnd,HWND_TOP,r.left,r.top,r.right-r.left,r.bottom-r.top,SWP_FRAMECHANGED);
  }
 }
 return DefWindowProcW(hwnd,msg,key,l);
}
int WINAPI WinMain(HINSTANCE instance,HINSTANCE,LPSTR args,int){
 bool demo=strstr(args,"--demo")!=nullptr; bool test=demo||strstr(args,"--test")!=nullptr;
 if(test)freopen("test.log","w",stderr);
 wchar_t path[32768];GetModuleFileNameW(nullptr,path,32768);
 pack=_wfopen(path,L"rb");unsigned start;
 if(!pack||fseek(pack,-4,SEEK_END)||fread(&start,4,1,pack)!=1||fseek(pack,start,SEEK_SET)||fread(&shaderSize,4,1,pack)!=1||shaderSize>100000)return 3;
 shader=(char*)malloc(shaderSize);if(fread(shader,1,shaderSize,pack)!=shaderSize)return 3;
 SetProcessDPIAware();
 int w=1440,h=810;
 WNDCLASSW cls={};cls.hInstance=instance;cls.lpszClassName=L"JejuAlley";cls.lpfnWndProc=proc;cls.hCursor=LoadCursor(nullptr,IDC_ARROW);
 RegisterClassW(&cls);
 int client=fmin(fmin(w,GetSystemMetrics(SM_CXSCREEN)*9/10),GetSystemMetrics(SM_CYSCREEN)*1.48);
 RECT rc={0,0,client,client*9/16};AdjustWindowRect(&rc,style,FALSE);
 HWND hwnd=CreateWindowW(cls.lpszClassName,L"Seongsan   /   WASD     Shift Fast     R Reset     F11 Fullscreen     Esc Exit",style,CW_USEDEFAULT,CW_USEDEFAULT,rc.right-rc.left,rc.bottom-rc.top,nullptr,nullptr,instance,nullptr);
 if(!hwnd)return 4;
 DXGI_SWAP_CHAIN_DESC sc={};sc.BufferDesc.Width=w;sc.BufferDesc.Height=h;sc.BufferDesc.Format=DXGI_FORMAT_R8G8B8A8_UNORM;sc.BufferUsage=DXGI_USAGE_RENDER_TARGET_OUTPUT;sc.BufferCount=2;sc.OutputWindow=hwnd;sc.SampleDesc.Count=1;sc.Windowed=TRUE;sc.SwapEffect=DXGI_SWAP_EFFECT_FLIP_DISCARD;
 IDXGISwapChain *swap;
 CHECK(D3D11CreateDeviceAndSwapChain(0,D3D_DRIVER_TYPE_HARDWARE,0,0,0,0,D3D11_SDK_VERSION,&sc,&swap,&dev,0,&ctx));
 #include "setup.inc"
 fclose(pack);
 ID3D11RenderTargetView *target=nullptr;
 ID3D11Texture2D *back=nullptr;
 auto resize=[&](int width,int height){
  ctx->OMSetRenderTargets(0,0,0);
  if(target){target->Release();back->Release();CHECK(swap->ResizeBuffers(0,width,height,DXGI_FORMAT_UNKNOWN,0));}
  CHECK(swap->GetBuffer(0,__uuidof(ID3D11Texture2D),(void**)&back));
  CHECK(dev->CreateRenderTargetView(back,0,&target));
 };
 resize(w,h);
 if(!test)ShowWindow(hwnd,SW_SHOW);
 FILE *movie=demo?fopen("walk.raw","wb"):nullptr; Surface capture(w,h,DXGI_FORMAT_R8G8B8A8_UNORM,true); Walker person;int frame=0;float time=0;
 LARGE_INTEGER freq,now,prev;QueryPerformanceFrequency(&freq);QueryPerformanceCounter(&prev);
 int bw=w,bh=h;
 while(true){
  MSG msg;
  while(PeekMessageW(&msg,0,0,0,PM_REMOVE)){
   if(msg.message==WM_QUIT)return 0;
   TranslateMessage(&msg);DispatchMessageW(&msg);
  }
  QueryPerformanceCounter(&now);
  float dt=test?1.f/30:fminf(.05f,float(now.QuadPart-prev.QuadPart)/freq.QuadPart);prev=now;
  if(!test&&(paused||IsIconic(hwnd))){Sleep(30);continue;}
  if(demo){keys['W']=frame<290;keys['A']=frame>=65&&frame<82;keys['D']=frame>=152&&frame<178;}else if(test){keys['W']=frame<90;keys['A']=frame>=26&&frame<42;keys['D']=frame>=54&&frame<73;keys['S']=frame>=90;}
  if(keys['R']){person=Walker{};pan=tilt=0;keys['R']=false;time=0;}
  person.step(dt,keys['W']-keys['S'],keys['D']-keys['A'],keys[VK_SHIFT]);
  time+=dt;
  if(!test){
   GetClientRect(hwnd,&rc);
   if(rc.right>0&&rc.bottom>0&&(rc.right!=bw||rc.bottom!=bh))resize(bw=rc.right,bh=rc.bottom);
   if(frame%6==0){
    wchar_t title[256];swprintf(title,256,L"SEONGSAN   /   WALK    %03d m   |   WASD   Shift fast   Drag to look   R reset   P pause   F11   Esc",int(person.z));
    SetWindowTextW(hwnd,title);
   }
  }
  float zero[4]={};ID3D11ShaderResourceView *empty=0;ctx->PSSetShaderResources(7,1,&empty);
  ctx->RSSetViewports(1,&vp);ctx->ClearRenderTargetView(sum.rtv,zero);ctx->OMSetRenderTargets(1,&sum.rtv,0);
  ctx->OMSetBlendState(add,0,~0u);ctx->PSSetShader(scene,0,0);
  for(int j=0;j<2;j++){
   float offset=j?.25f:-.25f;
   Params p={float(w),float(h),time,.5f,offset,-offset,float(frame%1024),.5f+offset,person.z,person.x+.032f*sinf(person.phase)*person.pace,person.phase,person.pace,pan,tilt,0,0};
   ctx->UpdateSubresource(buf,0,0,&p,0,0);ctx->Draw(3,0);
  }
  float scale=fminf(float(bw)/w,float(bh)/h);
  D3D11_VIEWPORT dest={(bw-w*scale)*.5f,(bh-h*scale)*.5f,w*scale,h*scale,0,1};
  ctx->RSSetViewports(1,&dest);ctx->OMSetRenderTargets(1,&target,0);ctx->ClearRenderTargetView(target,zero);
  ctx->OMSetBlendState(0,0,~0u);ctx->GenerateMips(sum.srv);ctx->PSSetShaderResources(7,1,&sum.srv);ctx->PSSetShader(finish,0,0);ctx->Draw(3,0);
  if(demo){ctx->CopyResource(capture.im,back); D3D11_MAPPED_SUBRESOURCE data;CHECK(ctx->Map(capture.im,0,D3D11_MAP_READ,0,&data)); for(int line=0;line<h;line++)fwrite((char*)data.pData+line*data.RowPitch,4,w,movie);ctx->Unmap(capture.im,0);}else if(test&&(frame==0||frame==41||frame==89||frame==160)){
   Surface cpu(w,h,DXGI_FORMAT_R8G8B8A8_UNORM,true);ctx->CopyResource(cpu.im,back);
   D3D11_MAPPED_SUBRESOURCE map;CHECK(ctx->Map(cpu.im,0,D3D11_MAP_READ,0,&map));
   char name[40];sprintf(name,"test%d.raw",frame);FILE *f=fopen(name,"wb");
   for(int y=0;y<h;y++)fwrite((char*)map.pData+y*map.RowPitch,4,w,f);
   fclose(f);ctx->Unmap(cpu.im,0);cpu.im->Release();
   fprintf(stderr,"%d %.3f %.3f %.3f\n",frame,person.z,person.x,person.vz);
  }
  CHECK(swap->Present(test?0:1,0));
  frame++;if(test&&frame==(demo?300:161)){if(movie)fclose(movie);return 0;}
 }
}



