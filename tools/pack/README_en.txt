Animal Coworking (test build @VERSION@)
================================

The AI assistants on your computer, as little animals sitting at desks. Give them work, watch their screens, approve what they ask to do, and give them a pat on the head.

Getting started
1. Unzip the whole folder first. Don't double-click inside the zip.
2. Double-click "Animal Coworking.exe".
3. Windows may show a blue "Windows protected your PC" box, because this little game has no signing certificate. Click "More info", then "Run anyway".
4. You start on the rest screen; press any key to enter the office. Walk up to an animal and press E to give it work. Press N to hire more.

What you need
- Windows 10 or 11 (64-bit). A graphics card helps; if it's slow, press O and set Graphics to "Save power".
- For the animals to do real work, install at least one of these and log in once with your own account in its own app. If you already use one, nothing else to do.
    Claude Code    after installing, open a terminal, type claude and follow the login steps
    Codex          after installing, log in once
    OpenCode       the free models need no login
    Gemini CLI     after installing, run gemini in a terminal and log in once
  Installed somewhere the game can't find? Press N and, under "Made by", click "Locate …" to pick the program.
- With none of them installed the game runs in demo mode: the animals only pretend to work.

Accounts, quota and files
- Logging in happens in those apps themselves. The game never asks for or sees your password.
- Work uses your own account's quota. Every animal working at the same time uses its own share.
- Animals can write freely in their own folder. Before looking in other folders, going online or running commands they raise a paw: a small bar appears at the top right; talk to them or press H to see it. Read it before allowing. In "Auto" mode they rarely ask; while you're getting started, keep "Ask me".
- A past Claude Code or Codex conversation you bring back continues right in the original conversation, so you can see it in the original app. If the original is open somewhere else, a branch is made first so the two don't write at once.

Past conversations not found, or on another computer
- Press N, open "Past chats", then "Where to look". Usually nothing to do: the default Claude Code and Codex locations are checked automatically.
- Moved, or copied from an old computer: click "+ Add a folder" and pick the .claude or .codex folder. If the working folder isn't on this computer, you can only read the log.
- Used inside WSL: click "Look around", then the name that shows up.
- Remote computer: enter what you'd type after ssh (for example me@192.168.1.5). Key login without a password is required; the game never takes passwords. For a computer you haven't connected to before, first click "Connect once in a terminal", check the identity and type yes. If its conversations aren't in the default place, fill in the folder under "More". Linux, Mac and Windows (with its built-in OpenSSH server on) all work.

Letting animals work on a remote computer or in WSL
- Bring back a conversation from there, or pick that computer under "Works on" when hiring. Claude Code, Codex, Gemini CLI and OpenCode all work; install and log in over there yourself.
- They read files, change files and run commands on that computer, with the account logged in there. A copy of finished pictures and files comes back for you to see (anything over 20 MB stays there). On shared computers, keep "Ask me".

Off duty
- Clocked-out animals leave the building but their conversation stays open: you can still give them work, and they keep working from home ("Remote"). Only "Call back", "Back to office" or calling them to a free desk brings them back in.
- Letting someone go closes their conversation, but never deletes it: you can find it again under "Past chats".

Minimal mode
- Press O, open the Graphics tab and turn on "Minimal mode": no office, just the staff list on the left; click someone to talk to them. Lightest on the computer.

Phone remote (optional)
- The phone page is served by this computer, not by any other server: the computer must be on and awake and the game running.
- Install Tailscale (free) on both the phone and the computer and log in with the same account. Official guide: https://tailscale.com/docs/install
- The page only opens inside Tailscale; others on the same Wi-Fi can't reach it.
- Press O, open the General tab and turn on "Phone remote", scan the QR code with the phone camera and enter the key next to it. If Windows asks whether to allow network access, allow it.

Saves and language
- Press O and click "Saves…": keep several saves, load an earlier one, or start a new game. One is also saved automatically every 30 minutes and on quit (only the latest is kept).
- 中文：按 O，在“通用”页的“语言 Language”里选中文。

Where things are stored
- Roster and the animals' files: AnimalOffice in your user folder (for example C:\Users\you\AnimalOffice)
- Settings such as graphics and music: %APPDATA%\AnimalOffice
- To uninstall: close the game, wait a minute or two, then delete this folder and the two folders above. The animals' files are in there too; copy out anything you want to keep.

Keys
  WASD walk   mouse look around   Shift run   E see what they're doing / give work   F pat
  Space sit / stand   N staff (hire, call over)   B build   C meeting   O or Esc settings   M move desk   G clock out   F4 tidy desks   F11 fullscreen
  Double-click a screen to open the file with the app on your computer
  In the input box Enter sends, Shift+Enter adds a line
  Click a picture to enlarge it: Ctrl+wheel to zoom, drag to pan, D single / spread, 0 fit page
  Gamepad: left stick walk, right stick look, press left stick to run; A details, B back, X pat, Y staff, Start settings; with a panel open the stick moves the mouse and A clicks

Problems
- "Not connected to the backend" at the top left: wait ten seconds or so; if it stays, close the game and open it again.
- An animal says it isn't logged in: log in once in that app itself, then give the task again.
- When reporting, please include what you did, what you saw, and log.txt from the AnimalOffice folder in your user folder.

This is a personal test build, not affiliated with or endorsed by Anthropic, OpenAI, Google or the OpenCode authors. Please don't pass it on.
Sources for the music and recordings, and the licenses of the open-source parts used, are in the licenses folder.
