// SPDX-License-Identifier: LicenseRef-MITNC-1.0
#include <stdio.h>
#include <string.h>
#include <stdbool.h>
typedef struct { int mode,stage,count,mlux,on; } Reading;
static bool parseLight(const char *s,Reading *out) {
    Reading r={0};
    if(sscanf(s,"als: m=%d st=%d n=%*d:%*d rx=%*d err=%*d smp=%d tx=%*d mlux=%d sm=%*d nits=%*d upd=%*d sup=%*d man=%*d on=%d",
              &r.mode,&r.stage,&r.count,&r.mlux,&r.on)!=5 || r.mlux<0) return false;
    *out=r;
    return true;
}
typedef struct { int lux[3],level[4]; } ShengLightCurve;
static const ShengLightCurve defaultCurve={{10,50,150},{100,45,20,0}};
static bool validCurve(ShengLightCurve c) {
    if(c.lux[0]<1 || c.lux[0]>=c.lux[1] || c.lux[1]>=c.lux[2] || c.lux[2]>100000) return false;
    for(int i=0;i<4;i++) if(c.level[i]<0 || c.level[i]>100) return false;
    return true;
}
// Track the band, since two or more levels may be equal.
static int lightBand(ShengLightCurve c,int mlux,int previous) {
    if(previous<0 || previous>3){
        int i=0;
        while(i<3 && mlux>=c.lux[i]*1000) i++;
        return i;
    }
    int i=previous;
    while(i<3 && mlux>=c.lux[i]*1200) i++;
    while(i>0 && mlux<c.lux[i-1]*800) i--;
    return i;
}

typedef struct { int level; double since; } Pending;
static bool stableTarget(Pending *p,int n,double now) {
    if (p->level!=n) { p->level=n; p->since=now; return false; }
    return now-p->since>=1.5;
}
