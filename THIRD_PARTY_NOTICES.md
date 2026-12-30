# Third-party notices / 第三方部件

Animal Coworking's own code, 3D models, textures and synthesized sounds are under the MIT License (see `LICENSE`).
The parts below come from other people and keep their own licenses.

动物工友会自己的代码、3D 模型、贴图和合成的声音按 MIT 许可发布（见 `LICENSE`）。下面这些来自别人，各自的许可不变。

## Software / 软件

| Part | Where it is used | License |
|---|---|---|
| [Godot Engine](https://godotengine.org) 4.7 and its bundled components | the game itself (the packaged `.exe`) | MIT (Godot); components listed in `licenses/Godot.txt` of the package |
| [Node.js](https://nodejs.org) | runs the backend; the package ships `node.exe` | MIT and bundled licenses, see `licenses/Node.txt` of the package |
| [ws](https://github.com/websockets/ws) | WebSocket between game, backend and phone page | MIT |
| [MathJax](https://www.mathjax.org) 3.2.2 (`backend/vendor/tex2svg.mjs`, bundled build) | renders formulas in chat | Apache-2.0, see `tools/pack/licenses/MathJax.txt` |
| [OpenCode](https://opencode.ai) (`opencode-ai`, optional) | only if you install it as a source dependency; not shipped in the package | MIT |

The game talks to Claude Code, Codex, Gemini CLI and OpenCode that **you** install and log in to yourself. It does not include them and is not affiliated with Anthropic, OpenAI, Google or the OpenCode authors.

游戏调用的是你自己装好、自己登录的 Claude Code、Codex、Gemini CLI、OpenCode，游戏里不带它们，和 Anthropic、OpenAI、Google、OpenCode 作者都没有关系。

## Music and recordings / 音乐和录音

All music and outdoor recordings come from [OpenGameArt](https://opengameart.org) under **CC0** (public domain dedication).
The full list with authors and links is in [`game/assets/music/CREDITS.md`](game/assets/music/CREDITS.md). Thank you to everyone listed there.

音乐和窗外的录音都来自 OpenGameArt，许可是 CC0。作者和页面的完整列表在 `game/assets/music/CREDITS.md`，在此致谢。

## Fonts / 字体

The game uses fonts already on your computer (Microsoft YaHei on Windows; PingFang SC or Hiragino Sans GB on Mac; Noto Sans CJK elsewhere). No font files are included.

游戏用的是电脑上已有的字体（Windows 上是微软雅黑，Mac 上是苹方或冬青黑体），不附带字体文件。
