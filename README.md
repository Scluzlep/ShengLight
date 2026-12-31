# ShengLight 1.3

Ambient light adaptive keyboard backlight controller for Xiaomi Pad 6S Pro running UniXNU macOS.

[Download ShengLight 1.3](https://github.com/Scluzlep/ShengLight/raw/refs/heads/main/dist/ShengLight-1.3.zip)

小米平板 6S Pro 12.4（sheng）UniXNU macOS 原装 Pogo 键盘菜单栏工具。许可 MITNC-1.0，见 LICENSE。

## 安装

可直接运行 Install.command 更新。保留现有偏好。

解压到本地，保留同目录所有文件。用有 sudo 权限的普通账户双击 Install.command。需要 Apple Command Line Tools，首次提示安装工具时，装好后再双击一次。脚本在本机编译和临时签名，无需完整 Xcode。若系统拦截未公证脚本，请先审阅源码，再在系统设置的隐私与安全性中单独允许它。

输入本机管理员密码时终端不回显。成功后点菜单栏键盘图标。双击 Uninstall.command 可移除应用、偏好、登录项及对应授权。退出程序只影响本次登录，可从个人应用程序文件夹重新打开。

## 环境光诊断

自动模式只使用环境光。旧版若选择了跟随屏幕，更新后会切到环境光自动模式。菜单打开时手动模式也显示光照读数，精确到 0.001 lx，悬停可查看采样序号。光感按变化上报，相同读数可完成稳定确认。若始终显示零，双击 Diagnose.command，按提示遮挡再放开传感器。可单独运行诊断，无需安装或管理员权限。

## 使用

首次启动保留当前亮度。拖动滑块松手生效，⌥⌘[ 和 ⌥⌘] 分别降低和提高 10 个百分点。手动调节会退出自动模式。下次登录恢复上次的模式，手动模式恢复最后设置。数字表示驱动目标值，键盘闲置 30 秒熄灯时仍会保留这个值。

勾选「根据环境光自动调节」，按一下 Shift 唤醒键盘，等约 2–4 秒。打开菜单中的「调光曲线…」，拖动四个滑块设置各档背光。第一档从 0 lx 开始，其余三个起始照度可填 1–100000 的递增整数。有效改动自动保存，输入无效时沿用上次有效的分界点。「恢复默认」可还原下表。修改曲线不会切换手动和自动模式。

| 环境光 | 背光 |
|---|---|
| <10 lx | 100% |
| 10 至不足 50 lx | 45% |
| 50 至不足 150 lx | 20% |
| ≥150 lx | 关闭 |

每 2 秒读取一次，两次检查间隔至少 1.5 秒且目标相同才切换。阈值上下各留 20% 余量，例如超过或达到 180 lx 关闭，低于 120 lx 再开启。只在目标变化时写入。屏幕休眠暂停采样，超过 25 秒无键盘按键则暂停写入，以免干扰驱动闲置灭灯。手动模式仅在菜单展开时刷新。光感未启用、无样本或格式不兼容时保留当前设置，随时可拖动滑块。

## 兼容性与权限

在终端运行以下命令可检查传感器。

    sysctl -n kern.unixnu_als_diag | head -1

m=0 表示未开启。若固件支持，可在 UniXNU 启动配置中设置 als=1 只采集光照，已有有效的 als=2 可保留。工具不改启动参数或屏幕亮度。st=6 且 改变光照时 smp 增加表示采样中，mlux 除以 1000 即 lx。没有这个接口时仍可手动调节。

键盘接口读写均要求 root。安装程序通过 visudo 校验并安装 /private/etc/sudoers.d/shenglight-当前UID，仅允许该账户免密运行固定的 /usr/sbin/sysctl 读取命令和 101 条精确亮度写入命令。该账户的其他进程也能调用这些命令。安装会试写原值，可能短暂亮灯。程序本身以用户身份运行，不保存密码，不连接网络。应用位于 ~/Applications/ShengLight.app，登录项位于 ~/Library/LaunchAgents/io.scluzlep.ShengLight.plist。

接口依据见 [UniXNU-sheng 驱动](https://github.com/UniXNU/UniXNU-sheng/tree/d08f67e108e3a123ad42b42c308fbc417da20951/package) 的 BootDiagExport.c、ShengAls.c、KeyboardProbe.cpp 和 Wn8030.h。已在 Linux 检查调光算法、采样解析和脚本语法。需在 macOS 完成编译、授权及硬件测试。
