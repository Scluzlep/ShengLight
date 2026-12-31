#!/bin/bash
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
echo '环境光测试，约 12 秒。请保持设备唤醒。'
for ((i=0;i<13;i++)); do
    case $i in
        0) echo '先让光感接触室内光线。' >&2 ;;
        4) echo '现在遮住光感。' >&2 ;;
        8) echo '现在移开遮挡，换到明亮处。' >&2 ;;
    esac
    sysctl -n kern.unixnu_als_diag | grep -E '^als(-hid)?:'
    if (( i < 12 )); then sleep 1; fi
done | awk '
/^als-hid:/ { hid=$0 }
/^als: / {
    for(i=2;i<=NF;i++){split($i,a,"=");v[a[1]]=a[2]}
    print $0 > "/dev/stderr"
    if(v["m"]>0 && v["st"]==6 && v["smp"]>0 && v["on"]==1 && v["mlux"]~/^[0-9]+$/){
        x=v["mlux"]+0
        if(!n){lo=hi=x;first=v["smp"]}
        if(x<lo)lo=x
        if(x>hi)hi=x
        last=v["smp"];n++
    }
}
END{
    if(hid)print hid
    if(!NR || !("m" in v)) print "找不到环境光接口或输出格式不兼容。"
    else if(!n && v["m"]==0) print "驱动报告光感未开启。"
    else if(!n) print "未取得有效样本，请检查 st、smp 和 on。"
    else {
        printf "照度范围 %.3f 至 %.3f lx，采样序号 %s 至 %s。\n",lo/1000,hi/1000,first,last
        if(hi>lo)print "光照读数有变化。"
        else if(first==last)print "没有新样本。若光照已明显改变，请检查驱动上报。"
        else print "采样序号有更新，但照度值未变。"
    }
}'
