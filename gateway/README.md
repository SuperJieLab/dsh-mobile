# dsh-mobile-gateway

运行 dsh 那一侧的插件：把本机 dsh 的会话状态经两条通道暴露给 dsh-mobile 客户端，并承担客户端的鉴权。

下文路径默认相对 `src/`；带 `src/` 前缀的写法相对包根。

本包有三个入口，回答的不是同一个问题：

| 入口 | 回答的问题 | 位置 |
|---|---|---|
| 业务承接 | 手机的一条请求由谁接住 | `remote/http.ts`（一元）、`remote/server.ts`（流） |
| 插件加载 | dsh 的加载器何时把这个包挂进插件树 | `cordis.patch.yml` |
| DSH Desktop 状态与配置入口 | 浏览器里怎样打开本插件的状态与配置页 | `client/index.js`（`dsh.client`） |

浏览器半边由 `dsh.client` 加载：它在 `sidebar.panellist` 注册 `id: dsh-mobile`，并在
`main` 注册同一个 key；页面每 2 秒请求同源 `GET /dsh-mobile/status`（DSH webServer
`auth: required`），并从候选里选择或自定义 host/port，经 `POST /dsh-mobile/config` 保存。
保存走 `configEditor.edit`，随后 DSH 重启插件并按新值重建监听。状态来自
`src/desktop/listener-status.ts`：只有 `bindWithRetry` 的四个回调能改它；有 host 但首个
回调前接口回 503，不造第五种 state；`0.0.0.0` 只有用户确认告警后才保存，页面只展示具体候选。

## 请求路径

两条通道共用同一个端口，只在两处汇合：同一道认证闸门、同一批 ports。

### 一元通道 `POST /api/<命名空间>/<方法>`

```
src/index.ts          apply(ctx) 里 createRpcListener(...)
  ↓
remote/http.ts        createServer(respond) —— server 在这里创建
  ↓
                      respond()
                        · 路径不是 /rpc → 存活文本（/）或 404
                        · 方法不是 POST → 405
                        · 读 body：超过 1 MiB → 413；不是 JSON → 400
  ↓
                      两个凭据类操作绕过闸门（凭据在请求体内，不在头部）
                        op === pair | refresh → handleAuthOp → vault.pair / refresh
  ↓
                      vault.authenticate(authorization) → 无票即 401 + 协议信封
  ↓
protocol/rpc.ts       handle(message, …ports) —— switch 按 op 分派
  ↓
                      各 op 的处理器 → SessionPort / WritePort / ModelPort / CommandPort
  ↓
upstream/             ports 的实现：读宿主投影、读日志、把写泵到宿主、把命令整行交给宿主
```

### 流通道 `/api/remote.mux`

```
src/index.ts          apply(ctx) 里 attachStreamHandler(server, ...)
  ↓
remote/server.ts      server.on('upgrade') —— 不创建 server，只挂监听；
  ↓                    并把每条已认证的 socket 收进集合，供广播使用
remote/connection.ts  handleUpgrade(...) —— 与一元通道同一道闸门（无票即无 101）
  ↓                     101 之后进入成帧循环与心跳
remote/stream.ts      onClientText(...) —— 每条流的 open / cancel
  ↓                     泵：把 FollowSource 的事件折成 mux 帧
remote/egress.ts      send(...) —— 帧的出口：编码、写入、记录一行 perf
```

`remote/egress.ts` 只服务流通道；一元通道直接写响应体，不经帧编码。报文握手（101 / 404 / 401 / 400）与心跳 ping 不属于 mux 帧，因此不在该文件中。

### 命令通道

命令走一元通道：`command-catalog` 列出某会话当下可用的命令，`command-execute` 把整行原文交给宿主 —— 语法归宿主，网关不拆分名字与参数。应答仅表示已受理；结果经流上的 `command/run`、`command/done` 到达，按 `commandId` 配对。

## 目录职责

各目录的承诺（改动是否需要同步手机端）写在 `src/index.ts` 的头注释里，此处不再重复。

## 安装

从 npm 发布包安装（需要 node 满足 `engines.node`）：

```bash
npx @deepseek-ai/dsh@0.3.0-rc.4 plugin --profile web add @superjielab/dsh-mobile-gateway
```

如果 profile 里曾装过本仓库旧的无 scope 包 `dsh-mobile-gateway`，先移除旧包或换一个干净
profile 再装 npm 包，避免两个副本同时进入插件树。装好后启动 `npx @deepseek-ai/dsh@0.3.0-rc.4 web`，
日志出现 `[dsh-mobile-gateway] listening on …` 即就绪（首次使用看日志里的 6 位配对码）。

开发安装脚本位于 `gateway/install.sh`（需要本机有 pnpm 与满足上式的 Node）。在本仓库中
可直接装本工作区（profile 记 `link:` 指向本目录，改代码即生效；工作区移动或删除后该
profile 失效）：

```bash
cd gateway && ./install.sh
```

撤销全部已配对设备：

```bash
cd gateway && ./install.sh --revoke
```

已在 `gateway/` 目录时直接跑 `./install.sh --revoke`。
`--revoke` 把凭证文件清空成未配对状态，手机下一次请求收到 401，重新配对即可恢复；
没有凭证文件时明确说明本来就没有已配对设备。

发布：推 `gateway-vX.Y.Z` tag 触发 `.github/workflows/release-gateway.yml`，校验 tag 与
`package.json` 的 `version` 一致后跑测试、`npm pack`、`npm publish --access public`。
版本号只来自这个网关 tag，与 App 的 `ios-v*` 版本无关。

## 配置与配对

用 npm 装好插件（或本地开发安装）后启动 dsh：

```bash
npx @deepseek-ai/dsh@0.3.0-rc.4 web
```

日志出现 `[dsh-mobile-gateway] listening on …` 即表示网关就绪。网关绑定的是 **tailnet
地址**；dsh 与 Tailscale 谁先起来不定，地址没挂上时会看到 `listener not available yet —
retrying`，它会退避重试到地址出现（休眠唤醒、切网络后也一样），不用重启 dsh。一直不
变成 `listening` 才是真问题：先用 `tailscale ip -4` 核对地址是否与 App 里填的一致。

**监听地址与端口**：DSH Desktop 左侧的「DSH Mobile」页面显示当前监听状态，也能改
`host` / `port`。可从候选地址（Tailscale 优先，其后是局域网与仅本机）里选，或输入自定义
IPv4 后保存；保存会重启插件。没有显式 `host` 时网关不监听、页面显示未配置；选
`0.0.0.0` 会提示局域网可见。候选、状态与配置保存由同一页面处理，不需要改宿主源码。

**配对**：启动日志会打印六位配对码（10 分钟有效、一次使用）。在 App 的「设置 → 配对」
输入它；首次连接前还需在 App 的「设置 → 组网」填入 Tailnet 接入密钥、对端 IP / 主机与端口
（默认 `3081`）。已有组网身份后只改对端地址或端口，可以直接「保存并重新连接」，不需要
重填接入密钥。分组、会话详情、审批与运行控制等 App 内操作见主仓库的 `ios/README.md`。

**撤销设备**：`cd gateway && ./install.sh --revoke` 清空全部已配对凭证；手机下一次请求
即收到 401，重新走配对流程即可恢复。

## 验证

```
npm run typecheck      # tsc --noEmit，覆盖 src + tests + tools
npm run build          # tsc -p tsconfig.build.json，产出 dist/*.js（prepack 也会跑）
npm test               # typecheck → lint → build → node --test
```

门禁顺序是有意的：`node --test` 只剥类型、不做校验，类型闸门必须排在前面。类型出错时用例一行都不会运行。`npm test` 包含构建，测试读的是刚产出的 `dist/`。

在仓库内跑 CI 的同一入口时用 `gateway/scripts/ci.sh`：它只调上面的 `npm test`，把日志
写到 `gateway/ci-out/gateway.log`、写摘要并校验 `DSH_MIN_GATEWAY` 条数下限。这个包装
属于本目录的开发/CI 工具，不在 npm 发布物里；只改网关路径时由
`.github/workflows/ci-gateway.yml` 触发。仓库级共享副本与跨端判据由根 `scripts/check-repo.sh`
和 `.github/workflows/ci-repo.yml` 负责，不属于网关包入口。

## 插件加载

dsh 安装本包时读 `cordis.patch.yml`，把 `./dist/index.js` 作为一行插入插件树。`name` 是相对 patch 文件的路径，加载器在 patch 文件旁锚定它，因此文件内不含绝对路径，包被装到何处都成立。

`dist/index.js` 由 `src/index.ts` 经 `npm run build` 编译产出（相对导入重写为 `.js`）。`src/index.ts` 的 `inject` 声明所依赖的宿主服务；缺其中任何一个，cordis 会扣住 fiber —— 表现为进程已启动但没有开始监听。
