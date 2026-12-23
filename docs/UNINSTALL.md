# 卸载与恢复系统默认

**中文** | [English](UNINSTALL.en.md)

所有卸载路径都会**先恢复硬件默认**：风扇回到系统自动、充电上限回到 100%、停充键清零、适配器输入恢复。

## 1. 只想恢复默认，不卸载

- 应用内：总览页或散热页点「恢复系统自动」（调用 `restoreAll`，同时恢复风扇自动与充电上限 100%）；或电池页把上限拖回 100%。
- 退出应用：默认行为即「退出时恢复系统默认」；只要 Helper 在线，退出瞬间执行。
- 如果开启了「退出后保持当前设置」：先在设置里改回默认，或直接卸载 Helper（见下）。

## 2. 卸载 Helper（保留 App）

- 应用内：「设置 → 特权 Helper → 卸载 Helper 并恢复默认」，输入管理员密码。
- 终端（等价）：

```sh
sudo /bin/sh /Applications/Banlance.app/Contents/Resources/uninstall-helper.sh
```

脚本顺序：

1. 读取 `/Library/Application Support/Banlance/token`，向 `/var/run/banlance.sock` 发送 `restoreAll`；
2. `launchctl bootout system/com.banlance.helper`，Helper 收到 SIGTERM 后再次执行恢复默认并退出；
3. 删除 `/Library/LaunchDaemons/com.banlance.helper.plist`、`/Library/PrivilegedHelperTools/com.banlance.helper`、`/var/run/banlance.sock`、`/var/run/banlance.lock`、`/Library/Application Support/Banlance/`。

## 3. 完全卸载应用

1. 先按上一节卸载 Helper（否则 LaunchDaemon 会继续运行）。
2. 退出 Banlance；若开启过开机启动，在「设置 → 开机启动」关闭，或删除
   `~/Library/LaunchAgents/com.banlance.app.plist` 并 `launchctl bootout gui/$(id -u)/com.banlance.app`。
3. 把 `/Applications/Banlance.app` 移到废纸篓。
4. 可选：删除本地数据与日志（**会丢失作者信息、赞赏码、自定义预设、历史曲线**）：

```sh
rm -rf "$HOME/Library/Application Support/Banlance" "$HOME/Library/Logs/Banlance"
defaults delete com.banlance.app 2>/dev/null || true
```

## 4. 恢复默认的兜底情形

| 情形 | 结果 |
|---|---|
| App 正常退出（默认设置） | 立刻恢复系统默认 |
| App 崩溃 / 被强制结束 | Helper 45 秒心跳超时 → 看门狗恢复系统默认 |
| Helper 收到 SIGTERM / SIGINT / SIGHUP | 恢复系统默认后退出 |
| Helper 重新启动（重启电脑后） | 除非上次明确选择「退出后保持设置」且状态为保持，否则启动即恢复默认 |
| 卸载 Helper | 先 `restoreAll` 再移除文件 |
| 设置被系统拒绝、写入失败 | 该类控制回滚系统默认，界面与日志给出原因 |

## 5. 手动核对是否已恢复

```sh
.build/release/banlance-probe --battery    # 已接电源时充电应恢复，上限无残留
.build/release/banlance-probe --charge     # BCLM 应为 100（或原厂值），CH0B/CH0C/CHWA 为 0
.build/release/banlance-probe --fans       # 目标转速跟随系统，F%dMd=0
```

注：部分机型的 `F%dMd` 在系统自动模式下也可能读回 1；以实际转速是否随系统负载变化为准，
或直接重启电脑确认固件回到默认。
