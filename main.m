// SPDX-License-Identifier: LicenseRef-MITNC-1.0
#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#include <sys/sysctl.h>
#include "Light.h"

static NSString *const key=@"kern.unixnu_kb_backlight";
static int control(int value) {
    NSTask *t=[NSTask new];
    t.executableURL=[NSURL fileURLWithPath:@"/usr/bin/sudo"];
    t.arguments=value<0 ? @[@"-n",@"/usr/sbin/sysctl",@"-n",key] :
        @[@"-n",@"/usr/sbin/sysctl",@"-w",[NSString stringWithFormat:@"%@=%d",key,value]];
    NSPipe *out=[NSPipe pipe];
    t.standardOutput=out;
    t.standardError=[NSFileHandle fileHandleWithNullDevice];
    if(![t launchAndReturnError:NULL]) return -1;
    NSData *data=[out.fileHandleForReading readDataToEndOfFile];
    [t waitUntilExit];
    if(t.terminationStatus) return -1;
    if(value>=0) return value;
    NSString *str=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    int n;
    return str && sscanf(str.UTF8String,"%d",&n)==1 && n>=0 && n<=100 ? n : -1;
}
@interface Light : NSObject <NSApplicationDelegate,NSMenuDelegate,NSTextFieldDelegate> {
    NSStatusItem *item;
    NSSlider *slider;
    NSTextField *number,*detail;
    NSMenuItem *automatic;
    NSUserDefaults *prefs;
    NSTimer *timer;
    int current,previous;
    ShengLightCurve curve;
    NSPanel *editor;
    NSTextField *edges[3], *values[4], *hint;
    NSSlider *levels[4];
    Pending pending;
    NSTimer *preview;
    BOOL sleeping,failed;
    EventHotKeyRef keys[2];
}
-(void)step:(int)delta;
@end
static OSStatus hotkey(EventHandlerCallRef handler,EventRef event,void *context) {
    EventHotKeyID k;
    if(GetEventParameter(event,kEventParamDirectObject,typeEventHotKeyID,NULL,sizeof k,NULL,&k)!=noErr || k.signature!='ShLt') return eventNotHandledErr;
    [(__bridge Light *)context step:k.id==1?-10:10];
    return noErr;
}
@implementation Light
-(void)render {
    number.stringValue=current<0?@"—":[NSString stringWithFormat:@"%d%%",current];
    slider.intValue=MAX(0,current);
    item.button.toolTip=[@"键盘背光  " stringByAppendingString:number.stringValue];
    if(failed) detail.stringValue=@"访问失败，请重新运行安装脚本";
}
-(void)apply:(int)n {
    n=MAX(0,MIN(100,n));
    if(n!=current || failed) {
        failed=control(n)<0;
        if(!failed) current=n;
    }
    [self render];
}
-(void)tick {
    if(sleeping || failed) return;
    detail.toolTip=nil;
    char buf[4096]={0};
    size_t len=sizeof(buf)-1;
    Reading r;
    if(sysctlbyname("kern.unixnu_als_diag",buf,&len,NULL,0) || !parseLight(buf,&r)){
        detail.stringValue=@"光照接口不可用，保留当前亮度"; pending.level=-1; return;
    }
    if(!r.mode){detail.stringValue=@"光感未开启，检查启动参数 als"; pending.level=-1;return;}
    if(r.stage!=6 || !r.on || r.count<=0){detail.stringValue=@"等待有效光照读数…";pending.level=-1;return;}
    detail.stringValue=[NSString stringWithFormat:@"环境光  %.3f lx",r.mlux/1000.0];
    detail.toolTip=[NSString stringWithFormat:@"采样序号 %d · 原始值 %d mlux",r.count,r.mlux];
    if(!automatic.state) return;
    if(CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateCombinedSessionState,kCGEventKeyDown)>25) {
        detail.stringValue=[detail.stringValue stringByAppendingString:@" · 等待按键"];
        pending.level=-1;return;
    }
    int band=lightBand(curve,r.mlux,previous);
    int n=curve.level[band];
    if(!stableTarget(&pending,n,NSProcessInfo.processInfo.systemUptime)) return;
    previous=band;
    if(n!=current) [self apply:n];
}
-(void)configure {
    [timer invalidate];timer=nil;
    previous=pending.level=-1;
    if(automatic.state){
        detail.stringValue=@"正在测量环境光…";
        timer=[NSTimer timerWithTimeInterval:2 target:self selector:@selector(poll:) userInfo:nil repeats:YES];
        timer.tolerance=0.35;
        [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
        [self tick];
    } else detail.stringValue=@"手动调节";
    [self render];
}
-(void)poll:(NSTimer *)t {[self tick];}
-(void)manual:(int)n {
    if(automatic.state){ automatic.state=NSControlStateValueOff;[prefs setBool:NO forKey:@"Auto"]; [self configure]; }
    detail.stringValue=@"手动调节";
    [self apply:n];
    if(!failed) [prefs setInteger:current forKey:@"Level"];
}
-(void)slide:(NSSlider *)s {[self manual:(int)lround(s.doubleValue)];}
-(void)step:(int)d {[self manual:MAX(0,current)+d];}
-(void)less:(id)sender {[self step:-10];}
-(void)more:(id)sender {[self step:10];}
-(void)toggle:(id)sender {
    automatic.state=automatic.state?NSControlStateValueOff:NSControlStateValueOn;
    [prefs setBool:automatic.state!=0 forKey:@"Auto"];
    if(!automatic.state && current>=0) [prefs setInteger:current forKey:@"Level"];
    [self configure];
}
-(void)sleep:(NSNotification *)n {sleeping=YES;[timer invalidate];timer=nil;}
-(void)wake:(NSNotification *)n {sleeping=NO;[self configure];}
-(void)menuDidClose:(NSMenu *)menu {[preview invalidate];preview=nil;}
-(void)previewLight:(NSTimer *)t {if(!timer) [self tick];}
-(void)menuWillOpen:(NSMenu *)menu {
    [preview invalidate];
    preview=[NSTimer timerWithTimeInterval:2 target:self selector:@selector(previewLight:) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:preview forMode:NSRunLoopCommonModes];
    current=control(-1);failed=current<0;
    if(!failed && !automatic.state) detail.stringValue=@"手动调节";
    [self tick];[self render];
}
-(void)loadCurve {
    curve=defaultCurve;
    NSArray *a=[prefs arrayForKey:@"CurveV1"];
    if(a.count!=7) return;
    ShengLightCurve c={0};
    for(int i=0;i<7;i++){
        if(![a[i] isKindOfClass:NSNumber.class]) return;
        if(i<3) c.lux[i]=[a[i] intValue];
        else c.level[i-3]=[a[i] intValue];
    }
    if(validCurve(c)) curve=c;
}
-(void)saveCurve {
    NSMutableArray *a=[NSMutableArray array];
    for(int i=0;i<3;i++) [a addObject:@(curve.lux[i])];
    for(int i=0;i<4;i++) [a addObject:@(curve.level[i])];
    [prefs setObject:a forKey:@"CurveV1"];
    previous=pending.level=-1;
    if(automatic.state) [self tick];
}
-(void)changeLevel:(NSSlider *)sender {
    int i=(int)sender.tag;
    int value=(int)lround(sender.doubleValue);
    values[i].stringValue=[NSString stringWithFormat:@"%d%%",value];
    if(curve.level[i]!=value){curve.level[i]=value;[self saveCurve];}
}
-(void)controlTextDidChange:(NSNotification *)note {
    ShengLightCurve c=curve;
    for(int i=0;i<3;i++){
        NSString *s=edges[i].stringValue;
        c.lux[i]=s.length<=6 && [s rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location==NSNotFound ? s.intValue:0;
    }
    if(!validCurve(c)){
        hint.textColor=NSColor.systemRedColor;
        hint.stringValue=@"分界点未保存，请按递增顺序填写 1–100000 的整数";
        return;
    }
    curve=c;[self saveCurve];[self showHint];
}
-(void)showHint {
    hint.textColor=NSColor.secondaryLabelColor;
    hint.stringValue=@"每档从左侧照度开始生效，修改自动保存。";
}
-(void)fillEditor {
    for(int i=0;i<4;i++){
        if(i) edges[i-1].intValue=curve.lux[i-1];
        levels[i].intValue=curve.level[i];
        values[i].stringValue=[NSString stringWithFormat:@"%d%%",curve.level[i]];
    }
    [self showHint];
}
-(void)resetCurve:(id)sender {
    [editor makeFirstResponder:nil];
    curve=defaultCurve;[self fillEditor];[self saveCurve];
}
-(void)openCurve:(id)sender {
    if(!editor){
        editor=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,416,298)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
        editor.title=@"自动调光曲线"; editor.releasedWhenClosed=NO;
        editor.hidesOnDeactivate=NO;
        NSView *v=editor.contentView;
        NSTextField *left=[NSTextField labelWithString:@"起始照度 (lx)"];
        NSTextField *right=[NSTextField labelWithString:@"键盘背光"];
        left.frame=NSMakeRect(21,255,105,21);
        right.frame=NSMakeRect(133,255,180,21);
        left.font=right.font=[NSFont boldSystemFontOfSize:13];
        [v addSubview:left];[v addSubview:right];
        for(int i=0;i<4;i++){
            CGFloat y=217-i*40;
            NSTextField *f=[NSTextField textFieldWithString:@"0"];
            f.frame=NSMakeRect(22,y,87,24);f.alignment=NSTextAlignmentRight;
            [f setAccessibilityLabel:[NSString stringWithFormat:@"第 %d 档起始照度",i+1]];
            if(i){edges[i-1]=f;f.delegate=self;} else {f.editable=NO;f.selectable=NO;f.bezeled=NO;f.drawsBackground=NO;}
            [v addSubview:f];
            NSSlider *s=[NSSlider sliderWithValue:0 minValue:0 maxValue:100 target:self action:@selector(changeLevel:)];
            s.frame=NSMakeRect(131,y,205,24);s.tag=i;s.continuous=YES;
            [s setAccessibilityLabel:[NSString stringWithFormat:@"第 %d 档键盘亮度",i+1]];
            levels[i]=s;[v addSubview:s];
            NSTextField *n=[NSTextField labelWithString:@""];
            n.frame=NSMakeRect(337,y+2,57,20);n.alignment=NSTextAlignmentRight;
            n.font=[NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightMedium];
            values[i]=n;[v addSubview:n];
        }
        hint=[NSTextField labelWithString:@""];
        hint.frame=NSMakeRect(21,61,378,22);hint.font=[NSFont systemFontOfSize:12];[v addSubview:hint];
        NSButton *reset=[NSButton buttonWithTitle:@"恢复默认" target:self action:@selector(resetCurve:)];
        reset.frame=NSMakeRect(15,14,104,32);[v addSubview:reset];
        NSButton *done=[NSButton buttonWithTitle:@"完成" target:editor action:@selector(performClose:)];
        done.keyEquivalent=@"\r";done.frame=NSMakeRect(311,14,89,32);[v addSubview:done];
        [editor center];
    }
    if(!editor.visible) [self fillEditor];
    [NSApp activateIgnoringOtherApps:YES];[editor makeKeyAndOrderFront:nil];
}
-(void)applicationDidFinishLaunching:(NSNotification *)note {
    prefs=[NSUserDefaults standardUserDefaults];
    if([prefs boolForKey:@"Follow"]) [prefs setBool:YES forKey:@"Auto"];
    [prefs removeObjectForKey:@"Follow"];
    [self loadCurve];
    current=control(-1); failed=current<0;
    item=[[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    item.button.image=[NSImage imageWithSystemSymbolName:@"keyboard" accessibilityDescription:@"键盘背光"];
    if(!item.button.image) item.button.title=@"背光";
    NSMenu *m=[NSMenu new];m.delegate=self;
    NSView *v=[[NSView alloc] initWithFrame:NSMakeRect(0,0,280,94)];
    NSTextField *title=[NSTextField labelWithString:@"键盘背光"];
    title.font=[NSFont boldSystemFontOfSize:14];title.frame=NSMakeRect(15,63,170,21);
    number=[NSTextField labelWithString:@""];
    number.font=[NSFont monospacedDigitSystemFontOfSize:14 weight:NSFontWeightMedium];
    number.alignment=NSTextAlignmentRight;number.frame=NSMakeRect(186,63,79,21);
    slider=[NSSlider sliderWithValue:0 minValue:0 maxValue:100 target:self action:@selector(slide:)];
    slider.frame=NSMakeRect(14,33,252,24);slider.continuous=NO;
    [slider setAccessibilityLabel:@"键盘亮度"];
    detail=[NSTextField labelWithString:@""];
    detail.frame=NSMakeRect(15,7,252,20);detail.font=[NSFont systemFontOfSize:12];detail.textColor=NSColor.secondaryLabelColor;
    for(NSView *view in @[title,number,slider,detail]) [v addSubview:view];
    NSMenuItem *head=[NSMenuItem new];head.view=v;[m addItem:head];
    automatic=[m addItemWithTitle:@"根据环境光自动调节" action:@selector(toggle:) keyEquivalent:@""];
    [m addItemWithTitle:@"调光曲线…" action:@selector(openCurve:) keyEquivalent:@""].target=self;
    automatic.target=self;automatic.state=[prefs boolForKey:@"Auto"]?1:0;
    [m addItem:NSMenuItem.separatorItem];
    EventTypeSpec type={kEventClassKeyboard,kEventHotKeyPressed};
    OSStatus ok=InstallApplicationEventHandler(hotkey,1,&type,(__bridge void *)self,NULL);
    for(int i=0;i<2;i++){
        EventHotKeyID ident={'ShLt',(UInt32)i+1};
        BOOL registered=!ok && RegisterEventHotKey(i?kVK_ANSI_RightBracket:kVK_ANSI_LeftBracket,cmdKey|optionKey,ident,GetApplicationEventTarget(),0,&keys[i])==noErr;
        NSString *name=i?@"调亮 10%":@"调暗 10%";
        if(registered) name=[name stringByAppendingString:i?@"     ⌥⌘]":@"     ⌥⌘["];
        else name=[name stringByAppendingString:@"（快捷键不可用）"];
        NSMenuItem *b=[m addItemWithTitle:name action:i?@selector(more:):@selector(less:) keyEquivalent:@""];
        b.target=self;
    }
    [m addItem:NSMenuItem.separatorItem];
    [m addItemWithTitle:@"退出 ShengLight" action:@selector(terminate:) keyEquivalent:@"q"].target=NSApp;
    item.menu=m;
    NSNotificationCenter *nc=NSWorkspace.sharedWorkspace.notificationCenter;
    [nc addObserver:self selector:@selector(sleep:) name:NSWorkspaceScreensDidSleepNotification object:nil];
    [nc addObserver:self selector:@selector(wake:) name:NSWorkspaceScreensDidWakeNotification object:nil];
    if(!automatic.state && !failed && [prefs objectForKey:@"Level"]) [self apply:(int)[prefs integerForKey:@"Level"]];
    [self configure];
}
@end
int main(void){
    @autoreleasepool {
        NSApplication *app=NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) Light *delegate=[Light new];app.delegate=delegate;
        [app run]; (void)delegate;
    }
    return 0;
}
