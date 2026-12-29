# DshMobile — iOS 客户端

把 dsh 的会话变成手机上可看、可追、可干预的对象。App 自身不推理、不存储：对话、上下文与工具执行都留在开发机上，手机只是远端观察与操作面板。手机主动连接网关，经 Tailscale 虚拟网（直连优先、中继兜底）；线上形状见主仓库 `contract/`。

本目录可以单独拷到仓库外任意名字的目录，用 Xcode 构建、跑测试和归档，不依赖网关源码或仓库根脚本。首次构建允许联网解析远程 SwiftPM 依赖。

## 要求

| | |
|---|---|
| 开发机 | macOS + Xcode 16 或更新 |
| 运行设备 | iOS 18.1 或更新的 iPhone，或同版本运行时模拟器 |
| 虚拟网络 | Tailscale 账号（或自建 headscale）与接入密钥 |

## 构建与运行

直接用 Xcode 打开 `ios/DshMobile.xcodeproj`，选择 `DshMobile` scheme，然后选模拟器或真机运行：

1. **模拟器**：不需要签名团队，也不需要 `ios/Config/Local.xcconfig`。选择任意 iPhone 模拟器后 Run。
2. **真机**：先按下节填好签名配置，在 Xcode 里选自己的开发团队与设备，再 Run。

首次构建会由 SwiftPM 联网解析 `LookinServer`；`TailscaleKit` 的二进制已经随工程放在 `ios/Vendor/TailscaleKit`，正常构建不需要重建。只有要重新生成它时才用 `ios/scripts/build-tailscale-kit.sh`（需要 Go 工具链与网络）。

### 签名配置

工程不硬编码开发团队。每个人的 bundle id 与团队放在被 git 忽略的 `ios/Config/Local.xcconfig`（可复制 `ios/Config/Shared.xcconfig` 的写法新建）：

```xcconfig
APP_BUNDLE_ID = com.yourname.dshmobile
DEVELOPMENT_TEAM = <你的 Team ID>
```

没有这个文件时，[Shared.xcconfig](Config/Shared.xcconfig) 用占位 bundle id 与空团队，模拟器仍可构建/测试；装到自己手机上则必须在 Xcode 里选一个可用团队或填写这两个值。不要提交 `Local.xcconfig`。

## 连接与使用

1. **组网**：在 Tailscale 后台创建接入密钥（`tskey-auth-…`），在 App 的「设置 → 组网」里填「对端 IP / 主机」与「端口」。对端地址是该机在 tailnet 中的地址（开发机上 `tailscale ip -4` 可查），不是局域网地址；端口默认 3081，若 profile 里改过 `port` 就填同一个值。首次接入还要填接入密钥；已有组网身份后只改地址或端口，可以直接「保存并重新连接」，不需要重填密钥。
2. **配对**：网关启动日志会打印六位配对码（10 分钟有效、一次使用）。在 App 的「设置 → 配对」中输入它。配对完成后，这台设备凭自己的凭证访问，不再需要配对码。
3. **使用**：回到会话列表即可看到该机器上的会话。顶部「等你处理」汇总待批准 / 待回答；会话总览按工作空间分组。进入会话可看实时消息流与折叠过程，等待审批时在卡片上决定；底部的模型与权限当前值打开运行控制，输入 `/` 打开当前会话的命令面板。
4. **解除**：在网关侧撤销全部已配对设备（主仓库的 `gateway/` 目录里执行 `./install.sh --revoke`）后，手机下一次请求会收到未授权响应，重新配对即可恢复。App 内「设置 → 诊断与操作历史」展开后可导出诊断包。

## 验证

本地与 CI 用同一套入口（可在任意 cwd 执行）：

```bash
ios/scripts/ci.sh           # 无参 = lint + judges + iOS 行为测试，全部跑
ios/scripts/ci.sh lint      # swiftlint 规则自测 + 全目录 lint（秒级）
ios/scripts/ci.sh judges    # 源码级判据 DshMobileJudges（macOS，不启 App）
ios/scripts/ci.sh ios       # 完整行为测试 DshMobileTests（模拟器）
ios/scripts/lint-selftest.sh  # 只验 swiftlint 规则自身
```

- 默认先找已启动的 iPhone 模拟器，否则找第一台可用 iPhone；要指定设备时设 `DSH_SIM_UDID`。
- 闸门把日志写到 `ios/ci-out/`，并对扫描文件数、判据条数与行为测试条数设下限（`DSH_MIN_LINT` / `DSH_MIN_JUDGES` / `DSH_MIN_IOS`）。
- 本机工具沙箱里 `xcodebuild` 的内层沙箱会被拒；`ios/scripts/ci.sh` 在 `CI` 未设时自动带上关闭它的标志。
- CI 在 `.github/workflows/ci-ios.yml`；只改 `ios/**` 时由它触发。仓库级的共享副本与跨端一致性另有入口，不是本目录构建的前置。

## 归档

归档由 `ios/scripts/release.sh` 完成。它把版本与符号一致性一起校验，输出到 `ios/build/`（已被 git 忽略）。

### 完整仓库

在准备发布的提交上打唯一的 `ios-vX.Y.Z` 标签：

```bash
git tag -a ios-v0.1.0 -m "DshMobile 0.1.0"
ios/scripts/release.sh          # 校验 tag/ios 子树，归档并校验 dSYM UUID
ios/scripts/release.sh --ipa    # 另外导出 development ipa（需要签名配置齐全）
```

- 版本只来自 HEAD 上的 `ios-vX.Y.Z`；0 个或多个 `ios-v*`、或版本不是 `x.y.z` 都会失败。完整 git 仓库内不接受 `--version/--build` 绕过 tag。
- `CFBundleShortVersionString` 取 tag 的版本；`CFBundleVersion` 是触及 `ios/` 的提交数，只改网关不会让它递增。
- 只要求 `ios/` 子树干净，根仓库其它目录未提交不阻止 iOS 归档。
- Release 归档要求钥匙串里有可用签名身份与自己的团队（来自 `Local.xcconfig` 或在 Xcode 中选择）；产物为 `ios/build/DshMobile.xcarchive`，脚本会核对 `DshMobile.app` 与 `DshMobile.app.dSYM` 的 UUID 一致，`--ipa` 只是可选的 development 导出。

### 脱离 git 的独立副本

把 `ios/` 单独拷走（目录名任意、没有 `.git`）时没有 tag 可读，调用方必须显式成对给出：

```bash
./scripts/release.sh --version 0.1.0 --build 1
```

缺任一项或格式不合法就拒绝；归档、dSYM 校验与可选 `--ipa` 不变。真机归档同样需要自己的签名配置。

### 发布 workflow

`.github/workflows/release-ios.yml` 由 `ios-v*` 标签触发，只跑 iOS 全部测试闸门作为发布前验证；它不签名、不产出归档或 IPA。真正可安装的归档仍在本机用 `ios/scripts/release.sh` 生成。
