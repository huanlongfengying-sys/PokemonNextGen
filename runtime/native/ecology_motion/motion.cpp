// Pure NextGen collision kernel, no mutable world ownership. Godot 4.7
// single-precision vector ABI, generated interface from installed engine.
// The authoritative fallback is ecology_spatial_motion.gd.
#include "gdextension_interface.h"
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <vector>
#include <array>
#include <unordered_map>
#include <unordered_set>
#include "third_party/sparse_spatial_hash.hpp"
using std::min; using std::max;
struct V { float x,y,z; float operator[](int i) const { return i==0?x:i==1?y:z; } };
struct P { float x,y; };
static_assert(sizeof(V)==12);
static V sub(V a,V b){return {a.x-b.x,a.y-b.y,a.z-b.z};}
static P center(V p,V b){return {p.x,float(double(p.y)-double(p.z)-double(b.y)*0.5)};}
static P sub2(P a,P b){return {a.x-b.x,a.y-b.y};}
static P lerp_step(P a,P d,float t){return {a.x+d.x*t,a.y+d.y*t};}
static double ab(double x){return std::abs(x);}
static double area_axis(float a,float b,double d){
 return min(min(double(a),double(b)),max(0.0,(double(a)+double(b))*0.5-d));
}
static double area(V a,V pa,V b,V pb){
 P d=sub2(center(pa,a),center(pb,b));
 return area_axis(a.x,b.x,ab(d.x))*area_axis(a.y,b.y,ab(d.y));
}
static double swept_area(V a,V af,V at,V b,V bf,V bt){
 P f=sub2(center(af,a),center(bf,b)), t=sub2(center(at,a),center(bt,b));
 if(f.x==t.x && f.y==t.y) return area(a,af,b,bf);
 const float hx=(a.x+b.x)*0.5f, hy=(a.y+b.y)*0.5f;
 if(min(f.x,t.x)>=hx || max(f.x,t.x)<=-hx || min(f.y,t.y)>=hy || max(f.y,t.y)<=-hy) return 0;
 P d=sub2(t,f); double highest=0;
 for(int k=0;k<4;k++){
  P lo=lerp_step(f,d,float(k)*0.25f), hi=lerp_step(f,d,float(k+1)*0.25f);
  double dx=double(lo.x)*hi.x<=0?0:min(ab(lo.x),ab(hi.x));
  double dy=double(lo.y)*hi.y<=0?0:min(ab(lo.y),ab(hi.y));
  highest=max(highest,area_axis(a.x,b.x,dx)*area_axis(a.y,b.y,dy));
 }
 return highest;
}
static bool inside_extent(V d,V e){return ab(d.x)<e.x && ab(d.y)<e.y && ab(d.z)<e.z;}
static bool sweep(V f,V t,V c,V e){
 double lo=0,hi=1; V d=sub(t,f);
 for(int i=0;i<3;i++){
  if(ab(d[i])<0.00001){if(ab(double(f[i])-c[i])>=e[i]) return false;continue;}
  double x=(double(c[i])-e[i]-f[i])/d[i], y=(double(c[i])+e[i]-f[i])/d[i];
  lo=max(lo,min(x,y));hi=min(hi,max(x,y));if(lo>=hi)return false;
 }
 return lo<hi;
}
struct Entry { V bp,bf,bt,extent,body; bool moving; };
static bool permits(V own,V from,V to,const std::vector<Entry>& es,bool physical){
 if(physical)for(const auto& b:es){
  V rf=sub(from,b.bf),rt=sub(to,b.bt),e=b.extent;
  bool near=true;
  for(int k=0;k<3;k++)if(min(rf[k],rt[k])>=e[k]||max(rf[k],rt[k])<=-e[k]){near=false;break;}
  if(!near)continue;
  if(inside_extent(sub(to,b.bp),e))return false;
  if(b.moving){
   if(!inside_extent(rf,e)&&sweep(rf,rt,{0,0,0},e))return false;
   continue;
  }
  if(double(b.bp.x)<double(min(from.x,to.x))-e.x||double(b.bp.x)>double(max(from.x,to.x))+e.x||
     double(b.bp.y)<double(min(from.y,to.y))-e.y||double(b.bp.y)>double(max(from.y,to.y))+e.y)continue;
  if(!inside_extent(sub(from,b.bp),e)&&sweep(from,to,b.bp,e))return false;
 }
 double used=0,old_used=0,end_used=0;
 for(size_t i=0;i<es.size();i++){
  const Entry& b=es[i]; const V bb=b.body;
  double amount=swept_area(own,from,to,bb,b.bf,b.bt);
  if(amount<=0)continue;
  double old=area(own,from,bb,b.bf),end=area(own,to,bb,b.bt);
  used+=amount;old_used+=old;end_used+=end;
  double ou=amount,oo=old,oe=end;
  for(size_t j=0;j<es.size();j++){
   if(j==i)continue;
   const Entry& c=es[j];
   double extra=swept_area(bb,b.bf,b.bt,c.body,c.bf,c.bt);
   if(extra<=0)continue;
   ou+=extra;oo+=area(bb,b.bf,c.body,c.bf);oe+=area(bb,b.bt,c.body,c.bt);
  }
  double limit=double(bb.z)*0.5;
  if(ou>limit&&!(old>0&&oo>limit&&oe<oo&&ou<=oo+0.001))return false;
 }
 double lim=double(own.z)*0.5;
 return used<=lim||(old_used>lim&&end_used<old_used&&used<=old_used+0.001);
}
static GDExtensionInterfaceGetProcAddress get_proc;
static GDExtensionClassLibraryPtr lib;
template<class T> static T api(const char* n){return reinterpret_cast<T>(get_proc(n));}
static GDExtensionInterfaceStringNameNewWithUtf8Chars sn_new;
static GDExtensionInterfaceStringNewWithUtf8Chars str_new;
static GDExtensionPtrDestructor sn_destroy,str_destroy,arr_destroy;
static GDExtensionTypeFromVariantConstructorFunc to_vec,to_arr,to_bool;
static GDExtensionTypeFromVariantConstructorFunc to_int;
static GDExtensionVariantFromTypeConstructorFunc from_bool;
static GDExtensionVariantFromTypeConstructorFunc from_int;
static GDExtensionInterfaceVariantDestroy var_destroy;
static GDExtensionInterfaceVariantGetType var_type;
static GDExtensionInterfacePackedVector3ArrayOperatorIndexConst arr_at;
static GDExtensionPtrBuiltInMethod arr_size;
static GDExtensionPtrBuiltInMethod f64_size,f64_resize;
static GDExtensionPtrConstructor f64_new;
static GDExtensionPtrDestructor f64_destroy;
static GDExtensionTypeFromVariantConstructorFunc to_f64;
static GDExtensionVariantFromTypeConstructorFunc from_f64;
static GDExtensionInterfacePackedFloat64ArrayOperatorIndex f64_at;
static GDExtensionInterfacePackedFloat64ArrayOperatorIndexConst f64_at_const;
struct alignas(8) SN{unsigned char bytes[8]{};SN(const char*s){sn_new(bytes,s);}~SN(){sn_destroy(bytes);}};
struct alignas(8) ST{unsigned char bytes[8]{};ST(const char*s){str_new(bytes,s);}~ST(){str_destroy(bytes);}};
static GDExtensionBool packed_permits(V own,V f,V t,GDExtensionConstTypePtr packed,GDExtensionBool physical){
 int64_t n=0;arr_size(const_cast<void*>(packed),nullptr,&n,0);
 if(n<0||n%6!=0||n>600000)return false;
 std::vector<Entry> es;es.reserve(size_t(n/6));
 for(int64_t i=0;i<n;i+=6){
  auto get=[&](int64_t j){V v;std::memcpy(&v,arr_at(packed,j),sizeof(V));return v;};
  es.push_back({get(i),get(i+1),get(i+2),get(i+3),get(i+4),get(i+5).x>0});
 }
 return permits(own,f,t,es,physical!=0)?1:0;
}
static void ptrcall(void*,GDExtensionClassInstancePtr,const GDExtensionConstTypePtr* a,GDExtensionTypePtr result){
 *static_cast<GDExtensionBool*>(result)=packed_permits(*static_cast<const V*>(a[0]),*static_cast<const V*>(a[1]),*static_cast<const V*>(a[2]),a[3],*static_cast<const GDExtensionBool*>(a[4]));
}
static void call(void*,GDExtensionClassInstancePtr,const GDExtensionConstVariantPtr* a,GDExtensionInt n,GDExtensionVariantPtr result,GDExtensionCallError* err){
 GDExtensionBool ret=0;
 err->error=GDEXTENSION_CALL_OK;
 if(n!=5){err->error=n<5?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;err->expected=5;}
 else{
  const GDExtensionVariantType types[5]={GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY,GDEXTENSION_VARIANT_TYPE_BOOL};
  for(int i=0;i<5;i++)if(var_type(a[i])!=types[i]){err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=i;err->expected=types[i];break;}
  if(err->error==GDEXTENSION_CALL_OK){
   V v[3];for(int i=0;i<3;i++)to_vec(&v[i],const_cast<void*>(a[i]));
   alignas(8) unsigned char packed[16]{};to_arr(packed,const_cast<void*>(a[3]));
   GDExtensionBool physical=0;to_bool(&physical,const_cast<void*>(a[4]));
   ret=packed_permits(v[0],v[1],v[2],packed,physical);
   arr_destroy(packed);
  }
 }
 var_destroy(result);from_bool(result,&ret);
}
// Dense read-only snapshot of the same authoritative ThingGrid rows.
// Caller publishes each accepted movement before the next ordered query.
// Coarse reservations use the original swept-context path instead.
static GDExtensionBool indexed_permits(V own,V extent,V f,V t,GDExtensionConstTypePtr packed,int64_t self){
 int64_t n=0;arr_size(const_cast<void*>(packed),nullptr,&n,0);
 if(n<0||n%3!=0||n>300000||self<0||self>=n/3)return false;
 std::vector<Entry> es;es.reserve(size_t(n/3));
 for(int64_t i=0;i<n;i+=3){
  if(i/3==self)continue;
  auto get=[&](int64_t j){V v;std::memcpy(&v,arr_at(packed,j),sizeof(V));return v;};
  V p=get(i),e=get(i+1),b=get(i+2);
  es.push_back({p,p,p,{extent.x+e.x,extent.y+e.y,extent.z+e.z},b,false});
 }
 return permits(own,f,t,es,true)?1:0;
}
// Broad phase removes only rows that cannot contribute to the existing
// narrow phase. Preserve original index order and the neighbours of every
// actually covered body, including neighbours outside the mover's bounds.
static GDExtensionBool indexed_permits_local(V own,V extent,V f,V t,GDExtensionConstTypePtr packed,int64_t self){
 int64_t n=0;arr_size(const_cast<void*>(packed),nullptr,&n,0);
 if(n<3||n%3||n>300000||self<0||self>=n/3)return false;
 const size_t count=size_t(n/3);
 const auto* raw=static_cast<const unsigned char*>(arr_at(packed,0));
 if(!raw)return false;
 auto get=[&](size_t j){V v;std::memcpy(&v,raw+j*sizeof(V),sizeof(V));return v;};
 std::vector<unsigned char> selected(count,0);
 std::vector<size_t> direct;direct.reserve(16);
 for(size_t i=0;i<count;i++){
  if(i==size_t(self))continue;
  V p=get(i*3),e=get(i*3+1),b=get(i*3+2);
  V rf=sub(f,p),rt=sub(t,p),span={extent.x+e.x,extent.y+e.y,extent.z+e.z};
  bool near=true;
  for(int k=0;k<3;k++)if(min(rf[k],rt[k])>=span[k]||max(rf[k],rt[k])<=-span[k]){near=false;break;}
  if(near)selected[i]=1;
  if(swept_area(own,f,t,b,p,p)>0){selected[i]=1;direct.push_back(i);}
 }
 for(size_t i:direct){
  V p=get(i*3),b=get(i*3+2);
  for(size_t j=0;j<count;j++){
   if(j==size_t(self)||selected[j])continue;
   if(area(b,p,get(j*3+2),get(j*3))>0)selected[j]=1;
  }
 }
 std::vector<Entry> es;es.reserve(direct.size()*4+8);
 for(size_t i=0;i<count;i++)if(selected[i]){
  V p=get(i*3),e=get(i*3+1),b=get(i*3+2);
  es.push_back({p,p,p,{extent.x+e.x,extent.y+e.y,extent.z+e.z},b,false});
 }
 return permits(own,f,t,es,true)?1:0;
}
static void index_ptrcall(void* local,GDExtensionClassInstancePtr,const GDExtensionConstTypePtr* a,GDExtensionTypePtr result){
 auto fn=local?indexed_permits_local:indexed_permits;
 *static_cast<GDExtensionBool*>(result)=fn(*static_cast<const V*>(a[0]),*static_cast<const V*>(a[1]),*static_cast<const V*>(a[2]),*static_cast<const V*>(a[3]),a[4],*static_cast<const int64_t*>(a[5]));
}
static void index_call(void* local,GDExtensionClassInstancePtr,const GDExtensionConstVariantPtr* a,GDExtensionInt n,GDExtensionVariantPtr result,GDExtensionCallError* err){
 GDExtensionBool ret=0;err->error=GDEXTENSION_CALL_OK;
 if(n!=6){err->error=n<6?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;err->expected=6;}
 else{
  const GDExtensionVariantType types[6]={GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY,GDEXTENSION_VARIANT_TYPE_INT};
  for(int i=0;i<6;i++)if(var_type(a[i])!=types[i]){err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=i;err->expected=types[i];break;}
  if(err->error==GDEXTENSION_CALL_OK){
   V v[4];for(int i=0;i<4;i++)to_vec(&v[i],const_cast<void*>(a[i]));
   alignas(8) unsigned char packed[16]{};to_arr(packed,const_cast<void*>(a[4]));int64_t self=-1;to_int(&self,const_cast<void*>(a[5]));
   ret=(local?indexed_permits_local:indexed_permits)(v[0],v[1],v[2],v[3],packed,self);arr_destroy(packed);
  }
 }
 var_destroy(result);from_bool(result,&ret);
}
// Exact ordered, stationary-context batch. The upstream spatial hash is a
// conservative broad phase only. The same existing narrow phase owns legality.
// No native world persists after the call. Bit i is the accepted proposal i.
static int64_t batch_permits(GDExtensionConstTypePtr packed,GDExtensionConstTypePtr proposals){
 int64_t n=0,m=0;arr_size(const_cast<void*>(packed),nullptr,&n,0);arr_size(const_cast<void*>(proposals),nullptr,&m,0);
 if(n<3||n%3||n>300000||m<2||m%2||m>120)return -1;
 auto get=[](GDExtensionConstTypePtr a,int64_t j){V v;std::memcpy(&v,arr_at(a,j),sizeof(V));return v;};
 struct BodyRow{V p,e,b;};
 std::vector<BodyRow> bodies;std::vector<P> physical,projected;
 float emax=0,bmax=0;
 for(int64_t i=0;i<n;i+=3){
  V p=get(packed,i),e=get(packed,i+1),b=get(packed,i+2);
  if(!std::isfinite(p.x)||!std::isfinite(p.y)||!std::isfinite(p.z)||!std::isfinite(e.x)||!std::isfinite(e.y)||!std::isfinite(b.x)||!std::isfinite(b.y)||std::abs(p.x)>1e7f||std::abs(p.y)>1e7f||e.x<0||e.y<0||b.x<0||b.y<0||e.x>4096||e.y>4096||b.x>4096||b.y>4096)return -1;
  bodies.push_back({p,e,b});physical.push_back({p.x,p.y});projected.push_back(center(p,b));
  emax=max(emax,max(e.x,e.y));bmax=max(bmax,max(b.x,b.y));
 }
 // Upstream implementation supports array-like positions, incremental update_one.
 struct Point{float x,y;float operator[](size_t i)const{return i==0?x:y;}};
 using Grid=spatial::sparse_spatial_hash<Point,2>;
 std::vector<Point> phys,proj;phys.reserve(bodies.size());proj.reserve(bodies.size());
 for(size_t i=0;i<bodies.size();++i){phys.push_back({physical[i].x,physical[i].y});proj.push_back({projected[i].x,projected[i].y});}
 Grid pg(128.0f,{32768.0f,32768.0f},spatial::topology::infinite),vg(128.0f,{32768.0f,32768.0f},spatial::topology::infinite);
 pg.rebuild(phys);vg.rebuild(proj);
 std::vector<size_t> selected;std::vector<Entry> es;selected.reserve(bodies.size()*2);es.reserve(bodies.size());
 int64_t accepted=0;
 for(int64_t k=0;k<m;k+=2){
  V slot=get(proposals,k),t=get(proposals,k+1);
  if(!std::isfinite(slot.x)||slot.x<0||slot.x>=bodies.size()||std::floor(slot.x)!=slot.x||!std::isfinite(t.x)||!std::isfinite(t.y)||!std::isfinite(t.z))return -1;
  size_t i=size_t(slot.x);auto& a=bodies[i];V f=a.p;
  if(max(std::abs(t.x-f.x),std::abs(t.y-f.y))>8.01f||std::abs(t.z-f.z)>8.01f)return -1;
  selected.clear();es.clear();
  auto add=[&](size_t j){if(j!=i)selected.push_back(j);};
  float travel=max(std::abs(t.x-f.x),std::abs(t.y-f.y));
  pg.for_each_in_radius(max(a.e.x,a.e.y)+emax+travel+0.01f,std::array<float,2>{phys[i].x,phys[i].y},add);
  P pc=center(t,a.b);float projected_travel=max(std::abs(pc.x-proj[i][0]),std::abs(pc.y-proj[i][1]));
  // One direct overlap plus every neighbour of that overlapped body.
  // The radius uses max extents, not a fixed species or distance threshold.
  vg.for_each_in_radius(max(a.b.x,a.b.y)*0.5f+1.5f*bmax+projected_travel+0.01f,std::array<float,2>{proj[i].x,proj[i].y},add);
  std::sort(selected.begin(),selected.end());selected.erase(std::unique(selected.begin(),selected.end()),selected.end());
  for(size_t j:selected){const auto& b=bodies[j];es.push_back({b.p,b.p,b.p,{a.e.x+b.e.x,a.e.y+b.e.y,a.e.z+b.e.z},b.b,false});}
  if(permits(a.b,f,t,es,true)){
   accepted|=int64_t(1)<<(k/2);a.p=t;phys[i]={t.x,t.y};proj[i]={pc.x,pc.y};
   pg.update_one(i,phys[i]);vg.update_one(i,proj[i]);
  }
 }
 return accepted;
}
static void batch_ptrcall(void*,GDExtensionClassInstancePtr,const GDExtensionConstTypePtr* a,GDExtensionTypePtr result){
 *static_cast<int64_t*>(result)=batch_permits(a[0],a[1]);
}
static void batch_call(void*,GDExtensionClassInstancePtr,const GDExtensionConstVariantPtr* a,GDExtensionInt n,GDExtensionVariantPtr result,GDExtensionCallError* err){
 int64_t ret=-1;err->error=GDEXTENSION_CALL_OK;
 if(n!=2){err->error=n<2?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;err->expected=2;}
 else{
  for(int i=0;i<2;i++)if(var_type(a[i])!=GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY){err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=i;err->expected=GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY;break;}
  if(err->error==GDEXTENSION_CALL_OK){
   alignas(8) unsigned char rows[16]{},jobs[16]{};
   to_arr(rows,const_cast<void*>(a[0]));to_arr(jobs,const_cast<void*>(a[1]));
   ret=batch_permits(rows,jobs);arr_destroy(rows);arr_destroy(jobs);
  }
 }
 var_destroy(result);from_int(result,&ret);
}
// Ordered native integration of a proven event-free ground interval.
// The script owns all admissions, terrain, boundaries and biological
// transactions. Any uncertain contact/arrival returns the completed
// prefix; the original full motor executes the very next fixed step.
static constexpr int JOB=19,OUT=6;
static constexpr double DT=1.0/60.0;
static float plen(P p){return std::sqrt(p.x*p.x+p.y*p.y);}
static P psub(P a,P b){return {a.x-b.x,a.y-b.y};}
static P padd(P a,P b){return {a.x+b.x,a.y+b.y};}
static P pmul(P a,float k){return {a.x*k,a.y*k};}
static P pdiv(P a,float k){return {a.x/k,a.y/k};}
static P pnorm(P a){float n=plen(a);return n==0?P{0,0}:pdiv(a,n);}
static double snap6(double x){return std::floor(x/0.000001+0.5)*0.000001;}
static P quant(P a){return {float(snap6(a.x)),float(snap6(a.y))};}
static void write_f64(GDExtensionTypePtr out,const std::vector<double>& data){
 f64_new(out,nullptr);
 int64_t size=int64_t(data.size()),err=0;GDExtensionConstTypePtr arg=&size;
 f64_resize(out,&arg,&err,1);
 if(err==0)for(int64_t i=0;i<size;i++)*f64_at(out,i)=data[size_t(i)];
}
static std::vector<double> ground_span(GDExtensionConstTypePtr packed,GDExtensionConstTypePtr jobs,GDExtensionConstTypePtr solids,int64_t requested){
 int64_t n=0,m=0,z=0;
 arr_size(const_cast<void*>(packed),nullptr,&n,0);f64_size(const_cast<void*>(jobs),nullptr,&m,0);arr_size(const_cast<void*>(solids),nullptr,&z,0);
 if(n<3||n%3||n>300000||m<JOB||m%JOB||m>JOB*2048||z<0||z%2||z>400000||requested<1||requested>32)return {0};
 auto vget=[](GDExtensionConstTypePtr a,int64_t i){V v;std::memcpy(&v,arr_at(a,i),sizeof(V));return v;};
 auto get=[&](int64_t i){return *f64_at_const(jobs,i);};
 struct B{V p,e,b;};struct J{size_t slot;P goal,v,cell;double energy,root,hp,mode,thermal,inertia,terrain,energy_factor;bool flier;int64_t first,count;int direction;double vx_out=0,vy_out=0;};
 std::vector<B> bs;std::vector<J> js;
 for(int64_t i=0;i<n;i+=3)bs.push_back({vget(packed,i),vget(packed,i+1),vget(packed,i+2)});
 for(int64_t i=0;i<m;i+=JOB){
  for(int k=0;k<JOB;k++)if(!std::isfinite(get(i+k)))return {0};
  if(get(i)<0||get(i)>=bs.size()||std::floor(get(i))!=get(i)||get(i+16)<0||get(i+17)<0||get(i+16)+get(i+17)>z/2)return {0};
  J j{size_t(get(i)),{float(get(i+1)),float(get(i+2))},{float(get(i+3)),float(get(i+4))},{float(get(i+13)),float(get(i+14))},get(i+5),get(i+6),get(i+7),get(i+8),get(i+9),get(i+10),get(i+11),get(i+12),get(i+15)>0,int64_t(get(i+16)),int64_t(get(i+17)),int(get(i+18))};
  if(bs[j.slot].p.z!=0||j.inertia<=0||j.energy<0||j.energy>100||j.root<0||j.root>1)return {0};
  for(auto &other:js)if(other.slot==j.slot)return {0};
  js.push_back(j);
 }
 std::vector<Entry> es;es.reserve(bs.size());
 int64_t done=0;
 for(;done<requested;done++){
  auto prior_bs=bs;auto prior_js=js;bool barrier=false;
  for(auto& j:js){
   auto& a=bs[j.slot];P from{a.p.x,a.p.y};
   if(!j.flier&&j.energy<8){barrier=true;break;}
   P delta=psub(j.goal,from);double remaining=plen(delta);
   double condition=j.hp*(0.5+0.5*std::clamp(j.energy/100.0,0.0,1.0));condition*=j.thermal;
   double vmax=std::clamp(j.root*max(0.0,j.mode*condition),0.0,1.0)*480.0*j.terrain;
   double inertia=max(0.1,j.inertia);
   double stopping=std::sqrt(2.0*max(vmax,0.01)/(0.12*inertia)*remaining);
   P desired=pmul(pnorm(delta),float(min(vmax,stopping)));
   double oldlen=plen(j.v),desiredlen=plen(desired);
   double rate=max(oldlen,desiredlen)/max(0.01,(desiredlen<oldlen||j.v.x*desired.x+j.v.y*desired.y<0?0.12:0.18)*inertia);
   P diff=psub(desired,j.v);float dl=plen(diff),advance=float(rate*DT);
   P velocity=dl<=advance||dl<0.00001f?desired:padd(j.v,pmul(pdiv(diff,dl),advance));
   float vl=plen(velocity);if(vl>480.0f&&vl>0)velocity=pmul(pdiv(velocity,vl),480.0f);
   P step=pmul(velocity,float(DT));if(plen(step)>=remaining)step=delta;
   P to=quant(padd(from,step));
   if(plen(step)<0.000001||plen(psub(to,from))>8.001||std::round(to.x/32.0f)*32.0f!=j.cell.x||std::round(to.y/32.0f)*32.0f!=j.cell.y||plen(psub(to,j.cell))<0.0005||plen(psub(to,j.goal))<0.001){barrier=true;break;}
   V f{from.x,from.y,0},t{to.x,to.y,0};
   for(int64_t k=j.first;k<j.first+j.count;k++)if(sweep(f,t,vget(solids,k*2),vget(solids,k*2+1))){barrier=true;break;}
   if(barrier)break;
   es.clear();
   for(size_t k=0;k<bs.size();k++)if(k!=j.slot){const auto& b=bs[k];es.push_back({b.p,b.p,b.p,{a.e.x+b.e.x,a.e.y+b.e.y,a.e.z+b.e.z},b.b,false});}
   if(!permits(a.b,f,t,es,true)){barrier=true;break;}
   j.energy=snap6(max(0.0,j.energy-double(plen(psub(to,from)))/32.0*0.16*j.inertia*j.energy_factor));
   j.vx_out=snap6(velocity.x);j.vy_out=snap6(velocity.y);j.v=quant(velocity);j.direction=std::abs(step.x)>std::abs(step.y)?(step.x>0?6:4):(step.y>0?2:8);a.p=t;
  }
  if(barrier){bs.swap(prior_bs);js.swap(prior_js);break;}
 }
 std::vector<double> result{double(done)};if(done==0)return result;
 for(auto &j:js){auto a=bs[j.slot];result.insert(result.end(),{snap6(a.p.x),snap6(a.p.y),j.vx_out,j.vy_out,j.energy,double(j.direction)});}
 return result;
}
static void span_ptrcall(void*,GDExtensionClassInstancePtr,const GDExtensionConstTypePtr* a,GDExtensionTypePtr r){
 write_f64(r,ground_span(a[0],a[1],a[2],*static_cast<const int64_t*>(a[3])));
}
static void span_call(void*,GDExtensionClassInstancePtr,const GDExtensionConstVariantPtr* a,GDExtensionInt n,GDExtensionVariantPtr r,GDExtensionCallError* err){
 std::vector<double> data{0};err->error=GDEXTENSION_CALL_OK;
 if(n!=4){err->error=n<4?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;err->expected=4;}
 else{
  GDExtensionVariantType types[4]={GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY,GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY,GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY,GDEXTENSION_VARIANT_TYPE_INT};
  for(int i=0;i<4;i++)if(var_type(a[i])!=types[i]){err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=i;err->expected=types[i];break;}
  if(err->error==GDEXTENSION_CALL_OK){alignas(8) unsigned char rows[16]{},jobs[16]{},solids[16]{};int64_t count=0;
   to_arr(rows,const_cast<void*>(a[0]));to_f64(jobs,const_cast<void*>(a[1]));to_arr(solids,const_cast<void*>(a[2]));to_int(&count,const_cast<void*>(a[3]));
   data=ground_span(rows,jobs,solids,count);arr_destroy(rows);f64_destroy(jobs);arr_destroy(solids);
  }
 }
 alignas(8) unsigned char out[16]{};write_f64(out,data);var_destroy(r);from_f64(r,out);f64_destroy(out);
}
// Contiguous broad-phase for every carrier shape. Live semantic gates
// (ownership, phasing, medium and contact receipts) remain with the caller.
static std::vector<double> sweep_candidates(GDExtensionConstTypePtr packed,V f,V t,V extra){
 int64_t n=0;arr_size(const_cast<void*>(packed),nullptr,&n,0);
 std::vector<double> out;if(n<0||n%3||n>300000)return out;
 V lo{min(f.x,t.x),min(f.y,t.y),min(f.z,t.z)},hi{max(f.x,t.x),max(f.y,t.y),max(f.z,t.z)};
 for(int64_t i=0;i<n;i+=3){
  V p,e;std::memcpy(&p,arr_at(packed,i),sizeof(V));std::memcpy(&e,arr_at(packed,i+1),sizeof(V));
  bool near=true;for(int k=0;k<3;k++){double x=double(e[k])+extra[k]+0.001;if(double(p[k])+x<lo[k]||double(p[k])-x>hi[k]){near=false;break;}}
  if(near)out.push_back(double(i/3));
 }
 return out;
}
static void candidate_ptrcall(void*,GDExtensionClassInstancePtr,const GDExtensionConstTypePtr* a,GDExtensionTypePtr r){
 write_f64(r,sweep_candidates(a[0],*static_cast<const V*>(a[1]),*static_cast<const V*>(a[2]),*static_cast<const V*>(a[3])));
}
static void candidate_call(void*,GDExtensionClassInstancePtr,const GDExtensionConstVariantPtr* a,GDExtensionInt n,GDExtensionVariantPtr r,GDExtensionCallError* err){
 std::vector<double> data;err->error=GDEXTENSION_CALL_OK;
 if(n!=4){err->error=n<4?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;err->expected=4;}
 else{
  for(int i=0;i<4;i++)if(var_type(a[i])!=(i==0?GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY:GDEXTENSION_VARIANT_TYPE_VECTOR3)){err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=i;break;}
  if(err->error==GDEXTENSION_CALL_OK){alignas(8) unsigned char rows[16]{};V v[3];to_arr(rows,const_cast<void*>(a[0]));for(int i=0;i<3;i++)to_vec(&v[i],const_cast<void*>(a[i+1]));data=sweep_candidates(rows,v[0],v[1],v[2]);arr_destroy(rows);}
 }
 alignas(8) unsigned char out[16]{};write_f64(out,data);var_destroy(r);from_f64(r,out);f64_destroy(out);
}
// Exact body component of the existing GDScript ground mask. Static
// terrain and player exclusions remain authoritative in the caller. The
// returned coordinates preserve original insertion order and cover sums.
static std::vector<double> body_ground_mask(GDExtensionConstTypePtr packed,V extent,V own,GDExtensionConstTypePtr config){
 int64_t n=0,m=0;arr_size(const_cast<void*>(packed),nullptr,&n,0);f64_size(const_cast<void*>(config),nullptr,&m,0);
 if(n<3||n%3||n>300000||m!=8)return {-1};
 double c[8];for(int i=0;i<8;i++){c[i]=*f64_at_const(config,i);if(!std::isfinite(c[i])||std::abs(c[i])>10000000||std::floor(c[i])!=c[i])return {-1};}
 int self=int(c[0]),width=int(c[1]),height=int(c[2]);bool bounded=c[3]!=0;
 if(self<0||self>=n/3||width<=0||height<=0||width>100000||height>100000)return {-1};
 int bx=int(c[4]),by=int(c[5]),ex=int(c[6]),ey=int(c[7]);
 auto valid=[](V v){return std::isfinite(v.x)&&std::isfinite(v.y)&&std::isfinite(v.z);};
 if(!valid(extent)||!valid(own)||extent.x<0||extent.y<0||extent.z<0||extent.x>4096||extent.y>4096||own.x<0||own.y<0||own.x>4096||own.y>4096)return {-1};
 struct Row{V p,e,b;};
 std::vector<Row> rows;rows.reserve(size_t(n/3));
 for(int64_t i=0;i<n;i+=3){
  if(i/3==self)continue;
  V v[3];for(int j=0;j<3;j++)std::memcpy(&v[j],arr_at(packed,i+j),sizeof(V));
  if(!valid(v[0])||!valid(v[1])||!valid(v[2])||std::abs(v[0].x)>1e7||std::abs(v[0].y)>1e7||v[1].x<0||v[1].y<0||v[1].x>4096||v[1].y>4096||v[2].x<0||v[2].y<0||v[2].x>4096||v[2].y>4096)return {-1};
  rows.push_back({v[0],v[1],v[2]});
 }
 using Key=uint64_t;
 auto key=[](int x,int y){return (uint64_t(uint32_t(x))<<32)|uint32_t(y);};
 std::unordered_set<Key> blocked;
 std::vector<double> result;
 auto admit=[&](int x,int y){if(blocked.insert(key(x,y)).second){result.push_back(double(x));result.push_back(double(y));}};
 struct Contact{size_t row;double area;};
 std::unordered_map<Key,std::vector<Contact>> cover;
 std::vector<Key> cover_order;
 auto clip=[&](int& x0,int& y0,int& x1,int& y1){if(bounded){x0=max(x0,bx);y0=max(y0,by);x1=min(x1,ex);y1=min(y1,ey);}};
 for(size_t i=0;i<rows.size();i++){
  const auto& r=rows[i];V p=r.p,other=r.b;
  V span{extent.x+r.e.x,extent.y+r.e.y,extent.z+r.e.z};
  if(ab(p.z)<span.z){
   int x0=int(std::floor((double(p.x)-span.x)/32.0))+1,y0=int(std::floor((double(p.y)-span.y)/32.0))+1;
   int x1=int(std::ceil((double(p.x)+span.x)/32.0)),y1=int(std::ceil((double(p.y)+span.y)/32.0));
   clip(x0,y0,x1,y1);
   for(int x=x0;x<x1;x++)for(int y=y0;y<y1;y++)admit(x,y);
  }
  P pc=center(p,other);pc.y+=own.y*0.5f;
  P half{(own.x+other.x)*0.5f,(own.y+other.y)*0.5f};
  int x0=int(std::floor((double(pc.x)-half.x)/32.0))+1,y0=int(std::floor((double(pc.y)-half.y)/32.0))+1;
  int x1=int(std::ceil((double(pc.x)+half.x)/32.0)),y1=int(std::ceil((double(pc.y)+half.y)/32.0));
  clip(x0,y0,x1,y1);x0=max(x0,0);y0=max(y0,0);x1=min(x1,width);y1=min(y1,height);
  for(int x=x0;x<x1;x++)for(int y=y0;y<y1;y++){
   double amount=area(own,{float(x)*32.0f,float(y)*32.0f,0},other,p);
   if(amount<=0)continue;
   Key k=key(x,y);auto it=cover.find(k);
   if(it==cover.end()){cover_order.push_back(k);it=cover.emplace(k,std::vector<Contact>{}).first;}
   it->second.push_back({i,amount});
  }
 }
 // Existing pairwise cover excludes the querying actor. Only bodies
 // actually contacted by a candidate cell need their cumulative budget.
 std::vector<double> existing(rows.size(),-1.0);
 for(Key k:cover_order){
  if(blocked.count(k))continue;
  double used=0;
  for(auto contact:cover[k]){
   size_t i=contact.row;used+=contact.area;bool reject=used>double(own.z)*0.5;
   if(!reject){
    if(existing[i]<0){
     double total=0;const auto& r=rows[i];
     for(size_t j=0;j<rows.size();j++)if(j!=i)total+=area(r.b,r.p,rows[j].b,rows[j].p);
     existing[i]=total;
    }
    reject=contact.area+existing[i]>double(rows[i].b.z)*0.5;
   }
   if(reject){admit(int(int32_t(k>>32)),int(int32_t(k&0xffffffffu)));break;}
  }
 }
 return result;
}
static void mask_ptrcall(void*,GDExtensionClassInstancePtr,const GDExtensionConstTypePtr* a,GDExtensionTypePtr r){
 write_f64(r,body_ground_mask(a[0],*static_cast<const V*>(a[1]),*static_cast<const V*>(a[2]),a[3]));
}
static void mask_call(void*,GDExtensionClassInstancePtr,const GDExtensionConstVariantPtr* a,GDExtensionInt n,GDExtensionVariantPtr r,GDExtensionCallError* err){
 std::vector<double> data{-1};err->error=GDEXTENSION_CALL_OK;
 if(n!=4){err->error=n<4?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;err->expected=4;}
 else{
  GDExtensionVariantType types[4]={GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY};
  for(int i=0;i<4;i++)if(var_type(a[i])!=types[i]){err->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;err->argument=i;err->expected=types[i];break;}
  if(err->error==GDEXTENSION_CALL_OK){
   alignas(8) unsigned char rows[16]{},config[16]{};V v[2];to_arr(rows,const_cast<void*>(a[0]));to_vec(&v[0],const_cast<void*>(a[1]));to_vec(&v[1],const_cast<void*>(a[2]));to_f64(config,const_cast<void*>(a[3]));
   data=body_ground_mask(rows,v[0],v[1],config);arr_destroy(rows);f64_destroy(config);
  }
 }
 alignas(8) unsigned char out[16]{};write_f64(out,data);var_destroy(r);from_f64(r,out);f64_destroy(out);
}
static void free_instance(void*,GDExtensionClassInstancePtr){}
static void init(void*,GDExtensionInitializationLevel level){
 if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
 SN name("NextGenMotionNative"),parent("RefCounted"),method("permits"),empty("");
 ST hint("");
 GDExtensionClassCreationInfo6 ci{};ci.is_abstract=1;ci.is_exposed=1;ci.free_instance_func=free_instance;
 api<GDExtensionInterfaceClassdbRegisterExtensionClass6>("classdb_register_extension_class6")(lib,name.bytes,parent.bytes,&ci);
 SN size("size");
 arr_size=api<GDExtensionInterfaceVariantGetPtrBuiltinMethod>("variant_get_ptr_builtin_method")(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY,size.bytes,3173160232);
 SN names[5]={"own","from","to","rows","physical"};
 GDExtensionPropertyInfo args[5]{};
 GDExtensionVariantType types[5]={GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY,GDEXTENSION_VARIANT_TYPE_BOOL};
 GDExtensionClassMethodArgumentMetadata meta[5]{};
 for(int i=0;i<5;i++){args[i].type=types[i];args[i].name=names[i].bytes;args[i].class_name=empty.bytes;args[i].hint_string=hint.bytes;args[i].usage=6;}
 GDExtensionPropertyInfo ret{};ret.type=GDEXTENSION_VARIANT_TYPE_BOOL;ret.name=empty.bytes;ret.class_name=empty.bytes;ret.hint_string=hint.bytes;ret.usage=6;
 GDExtensionClassMethodInfo mi{};mi.name=method.bytes;mi.call_func=call;mi.ptrcall_func=ptrcall;mi.method_flags=GDEXTENSION_METHOD_FLAG_STATIC|GDEXTENSION_METHOD_FLAG_NORMAL;mi.has_return_value=1;mi.return_value_info=&ret;mi.argument_count=5;mi.arguments_info=args;mi.arguments_metadata=meta;
 api<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(lib,name.bytes,&mi);
 SN index_method("permits_index"),index_names[6]={"own","extent","from","to","rows","self_slot"};
 GDExtensionPropertyInfo index_args[6]{};GDExtensionClassMethodArgumentMetadata index_meta[6]{};
 for(int k=0;k<6;k++){index_args[k].type=k<4?GDEXTENSION_VARIANT_TYPE_VECTOR3:k==4?GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY:GDEXTENSION_VARIANT_TYPE_INT;index_args[k].name=index_names[k].bytes;index_args[k].class_name=empty.bytes;index_args[k].hint_string=hint.bytes;index_args[k].usage=6;}
 mi.name=index_method.bytes;mi.call_func=index_call;mi.ptrcall_func=index_ptrcall;mi.argument_count=6;mi.arguments_info=index_args;mi.arguments_metadata=index_meta;
 api<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(lib,name.bytes,&mi);
 SN local_method("permits_index_local");
 static int local_flag=1;
 mi.name=local_method.bytes;mi.method_userdata=&local_flag;
 api<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(lib,name.bytes,&mi);
 mi.method_userdata=nullptr;
 SN batch_method("permits_batch"),batch_names[2]={"rows","proposals"};
 GDExtensionPropertyInfo batch_args[2]{};GDExtensionClassMethodArgumentMetadata batch_meta[2]{};
 for(int k=0;k<2;k++){batch_args[k].type=GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY;batch_args[k].name=batch_names[k].bytes;batch_args[k].class_name=empty.bytes;batch_args[k].hint_string=hint.bytes;batch_args[k].usage=6;}
 GDExtensionPropertyInfo batch_ret=ret;batch_ret.type=GDEXTENSION_VARIANT_TYPE_INT;
 mi.name=batch_method.bytes;mi.call_func=batch_call;mi.ptrcall_func=batch_ptrcall;mi.argument_count=2;mi.arguments_info=batch_args;mi.arguments_metadata=batch_meta;mi.return_value_info=&batch_ret;
 api<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(lib,name.bytes,&mi);
 SN span_method("ground_span"),span_names[4]={"rows","jobs","solids","steps"},resize("resize");
 f64_size=api<GDExtensionInterfaceVariantGetPtrBuiltinMethod>("variant_get_ptr_builtin_method")(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY,size.bytes,3173160232);
 f64_resize=api<GDExtensionInterfaceVariantGetPtrBuiltinMethod>("variant_get_ptr_builtin_method")(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY,resize.bytes,848867239);
 GDExtensionPropertyInfo span_args[4]{};GDExtensionClassMethodArgumentMetadata span_meta[4]{};
 for(int k=0;k<4;k++){span_args[k].type=k==1?GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY:k==3?GDEXTENSION_VARIANT_TYPE_INT:GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY;span_args[k].name=span_names[k].bytes;span_args[k].class_name=empty.bytes;span_args[k].hint_string=hint.bytes;span_args[k].usage=6;}
 GDExtensionPropertyInfo span_ret=ret;span_ret.type=GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY;
 mi.name=span_method.bytes;mi.call_func=span_call;mi.ptrcall_func=span_ptrcall;mi.argument_count=4;mi.arguments_info=span_args;mi.arguments_metadata=span_meta;mi.return_value_info=&span_ret;
 api<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(lib,name.bytes,&mi);
 SN candidate_method("sweep_candidates"),candidate_names[4]={"rows","from","to","extra"};
 GDExtensionPropertyInfo candidate_args[4]{};GDExtensionClassMethodArgumentMetadata candidate_meta[4]{};
 for(int k=0;k<4;k++){candidate_args[k].type=k==0?GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY:GDEXTENSION_VARIANT_TYPE_VECTOR3;candidate_args[k].name=candidate_names[k].bytes;candidate_args[k].class_name=empty.bytes;candidate_args[k].hint_string=hint.bytes;candidate_args[k].usage=6;}
 mi.name=candidate_method.bytes;mi.call_func=candidate_call;mi.ptrcall_func=candidate_ptrcall;mi.arguments_info=candidate_args;mi.arguments_metadata=candidate_meta;
 api<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(lib,name.bytes,&mi);
 SN mask_method("body_ground_mask"),mask_names[4]={"rows","extent","projection","config"};
 GDExtensionPropertyInfo mask_args[4]{};GDExtensionClassMethodArgumentMetadata mask_meta[4]{};
 GDExtensionVariantType mask_types[4]={GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_VECTOR3,GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY};
 for(int k=0;k<4;k++){mask_args[k].type=mask_types[k];mask_args[k].name=mask_names[k].bytes;mask_args[k].class_name=empty.bytes;mask_args[k].hint_string=hint.bytes;mask_args[k].usage=6;}
 mi.name=mask_method.bytes;mi.call_func=mask_call;mi.ptrcall_func=mask_ptrcall;mi.argument_count=4;mi.arguments_info=mask_args;mi.arguments_metadata=mask_meta;mi.return_value_info=&span_ret;
 api<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(lib,name.bytes,&mi);
}
static void deinit(void*,GDExtensionInitializationLevel level){
 if(level==GDEXTENSION_INITIALIZATION_SCENE){SN name("NextGenMotionNative");api<GDExtensionInterfaceClassdbUnregisterExtensionClass>("classdb_unregister_extension_class")(lib,name.bytes);}
}
extern "C" __declspec(dllexport) GDExtensionBool nextgen_motion_init(GDExtensionInterfaceGetProcAddress p,GDExtensionClassLibraryPtr l,GDExtensionInitialization* i){
 get_proc=p;lib=l;
 sn_new=api<GDExtensionInterfaceStringNameNewWithUtf8Chars>("string_name_new_with_utf8_chars");
 str_new=api<GDExtensionInterfaceStringNewWithUtf8Chars>("string_new_with_utf8_chars");
 auto destruct=api<GDExtensionInterfaceVariantGetPtrDestructor>("variant_get_ptr_destructor");
 sn_destroy=destruct(GDEXTENSION_VARIANT_TYPE_STRING_NAME);str_destroy=destruct(GDEXTENSION_VARIANT_TYPE_STRING);arr_destroy=destruct(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY);
 auto to=api<GDExtensionInterfaceGetVariantToTypeConstructor>("get_variant_to_type_constructor");
 to_vec=to(GDEXTENSION_VARIANT_TYPE_VECTOR3);to_arr=to(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY);to_bool=to(GDEXTENSION_VARIANT_TYPE_BOOL);
 to_int=to(GDEXTENSION_VARIANT_TYPE_INT);
 from_bool=api<GDExtensionInterfaceGetVariantFromTypeConstructor>("get_variant_from_type_constructor")(GDEXTENSION_VARIANT_TYPE_BOOL);
 from_int=api<GDExtensionInterfaceGetVariantFromTypeConstructor>("get_variant_from_type_constructor")(GDEXTENSION_VARIANT_TYPE_INT);
 var_destroy=api<GDExtensionInterfaceVariantDestroy>("variant_destroy");var_type=api<GDExtensionInterfaceVariantGetType>("variant_get_type");
 arr_at=api<GDExtensionInterfacePackedVector3ArrayOperatorIndexConst>("packed_vector3_array_operator_index_const");
 f64_new=api<GDExtensionInterfaceVariantGetPtrConstructor>("variant_get_ptr_constructor")(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY,0);
 f64_destroy=destruct(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);to_f64=to(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);
 from_f64=api<GDExtensionInterfaceGetVariantFromTypeConstructor>("get_variant_from_type_constructor")(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);
 f64_at=api<GDExtensionInterfacePackedFloat64ArrayOperatorIndex>("packed_float64_array_operator_index");
 f64_at_const=api<GDExtensionInterfacePackedFloat64ArrayOperatorIndexConst>("packed_float64_array_operator_index_const");
 i->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;i->userdata=nullptr;i->initialize=init;i->deinitialize=deinit;return 1;
}
