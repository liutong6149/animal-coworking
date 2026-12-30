<p align="center"><img src="docs/logo_en.png" alt="Animal Coworking" width="560"></p>

# Animal Coworking · 动物工友会

[中文说明](README.zh.md)

A cozy 3D office where your real AI coding agents work as little animals.
Each employee is a real Claude Code, Codex, Gemini CLI or OpenCode session on your own computer: you hire them, give them tasks, watch their screens, approve what they want to do, and pat them on the head.

<p align="center"><img src="docs/demo.gif" alt="An animal employee draws a picture that appears on its monitor" width="640"></p>

<p align="center"><b><a href="https://github.com/liutong6149/animal-coworking/releases/latest">⬇ Download for Windows / Mac</a></b></p>

> Early version for Windows, plus an unsigned test build for Mac. Made for fun, by one person and a team of agents. It's a hobby project, so replies to issues may be slow.

## What you can do

- **Hire** a new employee, or bring back a past Claude Code / Codex conversation with its memory. Remote computers (Linux, Mac or Windows) over your own ssh, and WSL, work too.
- **Assign work** by walking up to a desk (E) and typing. See live what they read, write and run; finished pictures, PDFs, web pages and code show up on their screen.
- **Approve or refuse** each risky step (changing files outside their folder, running commands, going online). Or switch someone to Auto; deleting things and touching keys or settings still asks you.
- **Meetings**: call several employees into the meeting room and give everyone the same task.
- **Build rooms**, move desks, change the weather, the view outside and the decor. A starship setting is included.
- **Minimal mode** hides the office and keeps only the list and the chat.
- **Gamepad**: walk, look and reach every key with an Xbox-style controller; the on-screen hints switch to its buttons.
- **Phone remote** (optional): a web page you open over [Tailscale](https://tailscale.com) to talk to your staff and answer their requests.
- **Saves**: save the whole company, keep several, load an old one back.
- Chinese and English interface (Settings → Language).

## What you need

- Windows 10 or 11 (64-bit), or a Mac with Apple Silicon or Intel (test build). A graphics card helps; the "Save power" graphics setting runs on most laptops.
- At least one of these, installed and logged in **with your own account in its own app**:
  - [Claude Code](https://code.claude.com) (run `claude` once in a terminal and log in)
  - [Codex](https://developers.openai.com/codex): the CLI (`npm install -g @openai/codex`, then `codex login`). The desktop app's built-in copy is only used as a fallback
  - [Gemini CLI](https://geminicli.com) (`npm install -g @google/gemini-cli`). Since June 2026 personal Google accounts can't use Gemini CLI; use a Gemini API key, Vertex AI or your organization's Code Assist
  - [OpenCode](https://opencode.ai) (free models need no login)
- Without any of them you can still hire "Demo" employees, who only pretend to work.
- For remote computers: ssh key login to them already works from a terminal. The game uses your own ssh and its settings and never stores passwords. Linux, Mac and Windows (with its built-in OpenSSH server) are supported.

The game runs the unmodified official program you installed and signed in to yourself. It never asks for your password, never logs in for you, and never reads or stores your credentials. Work is done with **your** subscription or API key and uses **your** quota; each busy employee uses its own share. Subscription plans are meant for ordinary personal use, so for heavy use consider signing in with an API key. Please follow the terms of the service you use.

The game is free, open source and runs only on your computer. OpenAI allows local, open-source apps to use Codex this way but not commercial or hosted services, so please don't sell it or run it as an online service.

## Download and run

1. Download the zip for your system from the [Releases page](https://github.com/liutong6149/animal-coworking/releases/latest) and unzip it anywhere.
2. **Windows**: run `Animal Coworking.exe` (the Chinese build calls it `动物工友会.exe`). The program is not signed, so Windows SmartScreen may warn the first time: click "More info", then "Run anyway".
3. **Mac**: move `Animal Coworking.app` to Applications. It is not signed by Apple, so the first time right-click (or Control-click) it, choose Open, then Open again. If macOS still refuses, open System Settings → Privacy & Security and click "Open Anyway". The first start can take a while.
4. Your company is saved in the `AnimalOffice` folder in your home folder (`%USERPROFILE%\AnimalOffice` on Windows, `~/AnimalOffice` on Mac). Deleting the program does not delete it.

## Run from source

1. Install [Godot 4.7](https://godotengine.org/download) and [Node.js](https://nodejs.org) 24 (what we test with).
2. `cd backend && npm install`
3. Set the `GODOT` environment variable to your Godot executable, then run `tools\start.ps1` in PowerShell (add `-Mock` for demo mode).
   Or by hand: `node backend/server.js` in one terminal, then open `game/` in Godot and press Play.

Tests: `bash tools/selftest.sh desk hire` (game, offline), `cd backend && node --test test/office.test.js` (backend).

## Phone remote (optional)

The phone page is served by the game's own backend on the computer that runs the game. Nothing goes through our servers (there are none). So:

- The computer must be on, awake, and running the game. When the game closes, the phone page stops.
- The phone reaches the computer through **Tailscale**, a free private network between your own devices. The page listens only on the computer's Tailscale address, not on your Wi-Fi or the internet, so nobody else on the same network can reach it.

Setup, once:

1. Install Tailscale on the computer and on the phone, and log in to the **same account** on both. Official guides: [quickstart](https://tailscale.com/docs/how-to/quickstart), [Windows](https://tailscale.com/docs/install/windows), [Android](https://tailscale.com/docs/install/android), [iPhone and other devices](https://tailscale.com/docs/install).
2. In the game, open Settings (O) → Phone remote → On.
3. Scan the QR code with the phone camera, or type the address shown, then enter the key shown next to it. The phone remembers the key. On iPhone, Safari's "Add to Home Screen" makes it open like an app.
4. If Windows asks whether Node.js may use the network, allow it.

The key is shown only once; "New key" makes a fresh one and every paired phone must enter it again.

## Safety notes

- Employees can freely write inside their own folder. Anything else asks first, unless you chose "Always allow" or Auto.
- Auto mode is convenient but lets the agent act on its own. Start with "Ask me".
- Everything stays on your computer. The phone page only listens on your Tailscale address and needs a key shown in the game.
- The game never deletes a conversation. Letting an employee go closes the conversation; you can bring it back from "Past chats". When you bring back an old Claude Code or Codex conversation, the game works in a copy and later joins the new turns back into the original, keeping a backup.

## License

MIT, see [`LICENSE`](LICENSE). Third-party parts (Godot, Node.js, ws, MathJax, CC0 music and recordings) keep their own licenses: see [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

Claude and Claude Code are trademarks of Anthropic. Codex and ChatGPT are trademarks of OpenAI. Gemini is a trademark of Google. This is an independent fan project, not affiliated with or endorsed by any of these companies or the OpenCode authors. The name is a playful nod to Animal Crossing; this game has nothing to do with Nintendo.
