# keyboard-dim

Turn your MacBook screen brightness all the way down and the keyboard backlight turns off with it. Turn the screen back up and the keyboard returns to the level it had before.

macOS links the keyboard backlight to the ambient light sensor, not to the screen, so in a dark room a dimmed screen still sits above a glowing keyboard.

## Install

With [Homebrew](https://brew.sh):

```sh
brew install vesely/tap/keyboard-dim
brew services start keyboard-dim
```

It starts now and at every login.

Or paste this into Claude Code, Codex or another coding agent:

```text
Install keyboard-dim on this Mac: https://github.com/Vesely/keyboard-dim
If `brew` is available, run `brew install vesely/tap/keyboard-dim` and `brew services start keyboard-dim`.
If not, ask me whether to install Homebrew first or build from source as the README describes.
Finish with `keyboard-dim status` and check that the Service line says running.
```

<details>
<summary>Without Homebrew (build from source)</summary>

Needs the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/Vesely/keyboard-dim.git
cd keyboard-dim
make && sudo make install    # installs to /usr/local/bin
keyboard-dim service install # starts now and at login
```

</details>

## Usage

There is nothing to configure. To check what it sees:

```console
$ keyboard-dim status
Screen brightness:   72%
Keyboard backlight:  34%
Service:             Homebrew service running
```

All commands:

```
keyboard-dim run                       Run in the foreground (this is what the service runs)
keyboard-dim status                    Show screen and keyboard brightness and the service state
keyboard-dim service install           Start at login (for installs without Homebrew)
keyboard-dim service uninstall         Stop and remove that login service
```

Logs go to `$(brew --prefix)/var/log/keyboard-dim.log` (Homebrew) or `~/Library/Logs/keyboard-dim.log` (login service).

## How it works

Every 0.4 seconds it reads the built-in display brightness. When it reaches the very bottom of the range (press the brightness-down key until it can't go lower), it remembers the current keyboard level and fades the backlight to zero. When the screen gets brighter again, it puts the old level back. It doesn't matter whether you lowered the screen or macOS auto-brightness did.

The keyboard is turned off without saving that as your preference, and keyboard auto-brightness stays on. The level from before is stored, so a restarted `keyboard-dim` still restores it. After a crash it restarts right away, after a force-quit at your next login. Only one instance runs at a time.

## Is it safe?

- No root and no special permissions. It runs as your user.
- No network requests and no analytics. It writes only its log, a lock file, one stored value (the keyboard level from before dimming) and, with `service install`, its LaunchAgent file.
- About 3 MB of memory and under 0.1% CPU.
- The whole tool is about 400 lines of Swift in [`Sources/`](Sources).

macOS has no public API for screen brightness or the keyboard backlight, so `keyboard-dim` uses two private system frameworks: `DisplayServices` and `CoreBrightness`. [Lunar](https://github.com/alin23/Lunar) uses both of them too, and [MonitorControl](https://github.com/MonitorControl/MonitorControl) uses `DisplayServices`. A future macOS update could change them. `keyboard-dim` checks that every function it calls exists and exits with an error if one is missing.

## Compatibility

- MacBooks with a backlit built-in keyboard, macOS 13 or later.
- Tested on a MacBook Pro with Apple M5, macOS 27.2.
- Only the built-in display counts. External monitors are ignored.

Tried it on another Mac? Please [open an issue](https://github.com/Vesely/keyboard-dim/issues) with your model and macOS version, whether it worked or not.

## FAQ

**I turned the keyboard back on while the screen was dark, and it stayed on.** That's on purpose. Any change to the keyboard while the screen is at minimum counts as yours, including one made by keyboard auto-brightness, so `keyboard-dim` doesn't fight it. It takes over again the next time the screen goes from brighter to minimum.

**Can it dim the keyboard gradually instead of switching it off?** Not yet. It only turns it off at the bottom of the screen brightness range.

## Uninstall

```sh
brew services stop keyboard-dim
brew uninstall keyboard-dim
```

Without Homebrew: `keyboard-dim service uninstall && sudo make uninstall`.

## License

[MIT](LICENSE)
