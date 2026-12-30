<p align="center"><img src="docs/logo_zh.png" alt="动物工友会" width="560"></p>

# 动物工友会 · Animal Coworking

[English](README.md)

一间温馨的 3D 办公室，你电脑上真正的 AI 编程助手在这里是坐在工位上的小动物。
每位员工都是你自己电脑上真实的 Claude Code、Codex、Gemini CLI 或 OpenCode 会话：招人、派活、看它们的屏幕、批准它们想做的事，也可以摸摸头。

<p align="center"><img src="docs/demo.gif" alt="小动物画好的画出现在它的显示器上" width="640"></p>

<p align="center"><b><a href="https://github.com/liutong6149/animal-coworking/releases/latest">⬇ 下载 Windows / Mac 版</a></b></p>

> 早期版本，支持 Windows，另有一个没签名的 Mac 测试版。业余做着玩，一个人加一队 agent 一起做的。个人项目，Issues 回复可能比较慢。

## 能做什么

- **招人**：招新员工，或者把以前的 Claude Code / Codex 对话连同记忆一起请回来。也能用你自己的 ssh 连远程电脑（Linux、Mac、Windows 都行）、连 WSL。
- **派活**：走到工位前按 E 打字。实时看到 ta 在读什么、写什么、跑什么；做好的图、PDF、网页、代码会显示在 ta 的屏幕上。
- **批准或拒绝**每一步有风险的事（改自己文件夹以外的文件、运行命令、上网）。也可以把某位改成"自动"；删东西、碰钥匙和设置文件照样会问你。
- **开会**：把几位叫进会议室，一句话派给大家。
- **盖房间**、挪工位、换天气、换窗外和装潢。还有一套星际战舰场景。
- **极简模式**：不显示办公室，只留员工名单和对话。
- **手柄**：用 Xbox 那样的手柄走路、看、按所有键；用手柄时屏幕上的按键提示会换成手柄键。
- **手机遥控**（可选）：通过 [Tailscale](https://tailscale.com) 在手机上打开一个网页，和员工说话、批请示。
- **存档**：整个公司存成一份，可以存好几份，随时读回来。
- 中文、英文界面（设置 → 语言）。

## 需要什么

- Windows 10 或 11（64 位），或者 Mac（Apple 芯片或 Intel，测试版）。有独立显卡更流畅；画质选"省电"大多数笔记本都能跑。
- 至少装下面一家，并且**用你自己的账号在它自己的程序里**登录一次：
  - [Claude Code](https://code.claude.com)（在终端里运行一次 `claude` 并登录）
  - [Codex](https://developers.openai.com/codex)：命令行版（`npm install -g @openai/codex`，再运行一次 `codex login`）。桌面版自带的那份只在找不到命令行版时才用
  - [Gemini CLI](https://geminicli.com)（`npm install -g @google/gemini-cli`）。2026 年 6 月起个人 Google 账号不能再用 Gemini CLI，要用 Gemini API key、Vertex AI 或公司的 Code Assist
  - [OpenCode](https://opencode.ai)（免费模型不用登录）
- 一家都没装，也能招"模拟"员工：小动物只做演示。
- 要用远程电脑：先确认在终端里能用 ssh 密钥登录过去。游戏用的是你自己的 ssh 和它的设置，不存密码。支持 Linux、Mac 和 Windows（开着系统自带的 OpenSSH 服务）。

游戏启动的是你自己装好、自己登录好的官方原版程序。游戏不会问你要密码，不会替你登录，也不读、不存你的凭证。干活用的是**你自己**的订阅或 API key、**你自己**的额度；每多一位员工同时干活就多用一份。订阅套餐是给普通个人使用的，用得多的话建议改用 API key 登录。请遵守你所用服务的条款。

游戏免费、开源，只在你自己的电脑上运行。OpenAI 允许本机的开源程序这样用 Codex，但不允许商业或托管的服务这样用，所以请不要拿它收费，也不要做成在线服务。

## 下载和运行

1. 在 [Releases 页面](https://github.com/liutong6149/animal-coworking/releases/latest)下载你系统对应的 zip，解压到任意位置。
2. **Windows**：运行 `动物工友会.exe`（英文版叫 `Animal Coworking.exe`）。程序没有签名，第一次打开时 Windows 可能弹出"已保护你的电脑"：点"更多信息"，再点"仍要运行"。
3. **Mac**：把 `Animal Coworking.app` 拖进"应用程序"。它没有苹果签名，第一次要右键（或按住 Control 点）它，选"打开"，再点"打开"。如果还是打不开，去"系统设置 → 隐私与安全性"，点"仍要打开"。第一次启动会慢一些。
4. 公司存在你用户文件夹里的 `AnimalOffice` 里（Windows 是 `%USERPROFILE%\AnimalOffice`，Mac 是 `~/AnimalOffice`）。删掉程序不会删掉它。

## 从源码运行

1. 装好 [Godot 4.7](https://godotengine.org/download) 和 [Node.js](https://nodejs.org) 24（我们测试用的版本）。
2. `cd backend && npm install`
3. 把环境变量 `GODOT` 设成 Godot 程序的路径，在 PowerShell 里运行 `tools\start.ps1`（加 `-Mock` 是模拟模式）。
   也可以手动：一个终端里运行 `node backend/server.js`，再用 Godot 打开 `game/` 按运行。

测试：`bash tools/selftest.sh desk hire`（游戏，离线），`cd backend && node --test test/office.test.js`（后台）。

## 手机遥控（可选）

手机网页由运行游戏的那台电脑上的后台直接提供，不经过任何别的服务器（我们也没有服务器）。所以：

- 电脑要开着、不能睡眠，游戏要开着。关掉游戏，手机网页也就停了。
- 手机通过 **Tailscale** 连到电脑。Tailscale 是把你自己的几台设备连成一个私人网络的免费软件。网页只在电脑的 Tailscale 地址上开，不在 Wi-Fi 局域网上、也不在公网上，同一个 Wi-Fi 里的别人连不上。

第一次设置：

1. 电脑和手机都装 Tailscale，**用同一个账号**登录。官方教程：[快速开始](https://tailscale.com/docs/how-to/quickstart)、[Windows](https://tailscale.com/docs/install/windows)、[安卓](https://tailscale.com/docs/install/android)、[iPhone 和其他设备](https://tailscale.com/docs/install)（英文）。
2. 游戏里按 O 打开设置 →"手机遥控"→ 开。
3. 用手机相机扫二维码，或者在手机浏览器里输入显示的地址，再输入旁边显示的钥匙。手机会记住钥匙。iPhone 上在 Safari 里"添加到主屏幕"，用起来就像 app。
4. Windows 第一次问"是否允许 Node.js 访问网络"时，选允许。

钥匙只显示这一次；点"换钥匙"会换一把新的，配过的手机都要重新输。

## 安全提示

- 员工在自己的文件夹里可以随便写，别的都要先问你，除非你选了"以后都允许"或"自动"。
- "自动"省事，但 agent 会自己做决定。刚开始建议用"每次问我"。
- 所有东西都留在你的电脑上。手机网页只在你的 Tailscale 地址上开，还要输入游戏里显示的钥匙。
- 游戏从不删除对话。请员工离职只是关掉对话，在"以前的对话"里还能请回来。把以前的 Claude Code 或 Codex 对话请回来时，游戏在一份副本里干活，之后把新内容接回原对话，并留一份备份。

## 许可

MIT，见 [`LICENSE`](LICENSE)。第三方部件（Godot、Node.js、ws、MathJax、CC0 的音乐和录音）各自的许可不变，见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。

Claude、Claude Code 是 Anthropic 的商标；Codex、ChatGPT 是 OpenAI 的商标；Gemini 是 Google 的商标。这是独立的爱好者项目，和这些公司以及 OpenCode 的作者都没有关系，也没有得到它们的认可。名字是向《动物森友会》致敬的玩笑，游戏和任天堂没有关系。
