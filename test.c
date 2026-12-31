#include <assert.h>
#include "Light.h"
int main(void){
 Pending p={-1,0};
 assert(!stableTarget(&p,75,1) && !stableTarget(&p,75,1.1) && stableTarget(&p,75,3));
 assert(!stableTarget(&p,20,4) && !stableTarget(&p,45,5) && stableTarget(&p,45,7));
 Reading r;
 assert(parseLight("als: m=2 st=6 n=1:2 rx=87 err=0 smp=42 tx=3 mlux=10025 sm=123 nits=4 upd=0 sup=0 man=0 on=1 txe=0\nals-ev: ...",&r));
 assert(r.mode==2 && r.stage==6 && r.count==42 && r.mlux==10025 && r.on);
 assert(parseLight("als: m=1 st=6 n=1:2 rx=5 err=0 smp=1 tx=3 mlux=0 sm=0 nits=0 upd=0 sup=0 man=0 on=1 txe=0",&r));
 Pending dark={-1,0};
 assert(!stableTarget(&dark,defaultCurve.level[lightBand(defaultCurve,r.mlux,-1)],0));
 assert(stableTarget(&dark,defaultCurve.level[lightBand(defaultCurve,r.mlux,-1)],2) && dark.level==100);
 assert(!parseLight("als: m=1",&r));
 assert(!parseLight("als-hid: lux=0",&r));
 ShengLightCurve c=defaultCurve;
 assert(validCurve(c));
 assert(lightBand(c,10000,-1)==1 && lightBand(c,62000,-1)==2);
 assert(lightBand(c,11999,0)==0 && lightBand(c,12000,0)==1);
 assert(lightBand(c,8000,1)==1 && lightBand(c,7999,1)==0);
 assert(lightBand(c,179999,2)==2 && lightBand(c,180000,2)==3);
 assert(lightBand(c,0,3)==0 && lightBand(c,200000,0)==3);
 for(int i=0;i<250000;i++){
    int band=lightBand(c,i,-1);
    assert(band==lightBand(c,i,band) && band<=lightBand(c,i+1,-1));
 }
 c=(ShengLightCurve){{5,80,400},{95,95,25,5}};
 assert(validCurve(c) && c.level[lightBand(c,62000,-1)]==95);
 assert(lightBand(c,90000,1)==1 && lightBand(c,90000,2)==2);
 c.lux[0]=80;assert(!validCurve(c));
 c.lux[0]=0;assert(!validCurve(c));
 c=defaultCurve;c.level[3]=101;assert(!validCurve(c));
 c=defaultCurve;c.lux[2]=100001;assert(!validCurve(c));
 puts("ALS and curve tests passed");
}
