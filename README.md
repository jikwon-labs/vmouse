# vmouse

A second mouse and keyboard for AI agents on macOS.

The agent clicks and types inside one window. Your cursor stays where it is, and the app you're using stays in front.

<p align="center"><img src="docs/calc.gif" width="300" alt="A blue agent cursor pressing 1, 2, 8, ×, 2, 4, = in a background Calculator window"></p>

That's Calculator in the background, driven through vmouse. The blue arrow is the agent. My own cursor and front app didn't move while this was recorded.

## Why

Most computer-use setups move your real pointer, so you wait while the agent works. Browser agents leave you alone but can't reach desktop apps. A VM is safe, but your apps and logins aren't in it.

vmouse works in your own apps, with your logins, while you keep using the Mac.

- It finds buttons by name from the accessibility tree instead of guessing from screenshots. Screenshots are the fallback for apps that don't expose names.
- One call can carry a whole sequence. Seven Calculator clicks take 0.7 s.
- Send, Pay, Delete, Sign in and similar buttons pop a yes/no bubble next to the cursor. Only a click from you counts as yes.
- If an app jumps to the front, vmouse puts yours back, and keys you typed in between still land in your window.

<p align="center"><img src="docs/mail.gif" width="433" alt="The agent fills a mail form in a background Chrome window and stops at Send to ask"></p>

Filling a form in a background Chrome window. It stops at Send and asks first.

Use something else if you only need the web (a browser agent is simpler) or can't risk touching your Mac at all (use a VM).

## Install

1. Download `vmouse.dmg` from [Releases](https://github.com/jikwon-labs/vmouse/releases/latest), drag `vmouse.app` to Applications and open it once.
2. Register it with Claude Code:

   ```bash
   claude mcp add --scope user vmouse -- /Applications/vmouse.app/Contents/MacOS/vmouse mcp
   ```

3. Turn on Accessibility and Screen Recording for the app that runs it: your terminal, or `vmouse` itself if you use the Claude desktop app. `vmouse doctor` shows what's missing.

Apple Silicon, macOS 14.2 or later. Then try: "use vmouse to add 7 and 8 in Calculator".

## Several agents at once

- Each agent gets its own cursor color and name tag (Claude, Codex, Cursor...). Two sessions of the same agent show as "Claude" and "Claude 2". Set `VMOUSE_NAME` in the MCP entry to pick a name yourself.
- Each agent has its own clipboard. Copy and paste through vmouse (cmd+c, cmd+x, cmd+v, a Copy or Paste menu item or button) never change your clipboard, and agents don't see each other's. Pasting before the agent copied anything would paste your clipboard, so it asks first.

## Other things it does

- Hover in background windows: hover menus, tooltips and hover styles show up in Safari pages and native apps while the window stays behind yours. The first hover in a window can take a few seconds (longer for apps that have run for days). Try it from the terminal: `vmouse hover <window> <x> <y>`.
- Save a task that worked ("save that as invoice download") and replay it without the agent: `vmouse run "invoice download"`.
- Per-app rules: `vmouse rules Slack ask` (or `look`, `block`, `default`). Making a rule stricter is instant. Loosening one asks you.
- A log of what it clicked and what you allowed: `vmouse log`, `vmouse log 7 Slack`. Typed text isn't stored, only its length.

<p align="center"><img src="docs/board.gif" width="345" alt="The agent drags a slider and scrolls a list"></p>

## Limits

- Hover does not work in Chrome or Electron apps (Slack, VS Code...). They check the real pointer.
- While a hover is held (up to 30 seconds), the app under it ignores your own mouse moves. Switching to that app ends the hover at once.
- It uses private macOS APIs (SkyLight), so a macOS update can break it.
- If you and the agent work in the same window, you share the text caret.
- While an agent copies or pastes, your clipboard is lent to it for a fraction of a second. If you paste in exactly that moment, you may get the agent's text.
- Apps with almost no accessibility info fall back to screenshots and coordinates, like any other tool.
- Games that read the mouse hardware directly may not respond (untested).

## Build

```bash
./build.sh            # builds ./vmouse
test/all.sh           # build plus tests that don't touch the screen
test/all.sh screen    # full screen tests, VM only
scripts/release.sh 0.9.0
```

Event posting borrows from [trycua/cua](https://github.com/trycua/cua) (MIT). vmouse is MIT licensed.
