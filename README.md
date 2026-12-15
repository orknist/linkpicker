# LinkPicker

LinkPicker is a native macOS app. When another application opens an `http` or `https` link, LinkPicker shows a small picker. You choose a browser, copy the link, or dismiss it. If the timer runs out, the link is discarded. LinkPicker never opens a browser on its own. Opening the app from Launchpad shows Settings. A link opens the picker, and the app quits once that window is gone.

It is a standalone SwiftUI application. It does not install or talk to Finicky, a helper URL handler, Automator, or AppleScript.

<img width="454" height="330" alt="LinkPicker" src="https://github.com/user-attachments/assets/fc5fa562-2131-44cd-bea4-b9bbe0c828a8" />

Requires **macOS 14** or later on Apple silicon.

## Install with Homebrew

```sh
brew install --cask orknist/tap/linkpicker
```

Homebrew copies `LinkPicker.app` to `/Applications`. Upgrade later with:

```sh
brew update
brew upgrade --cask linkpicker
```

Open LinkPicker once and choose **Set LinkPicker as Default Browser…**. macOS asks you to confirm. LinkPicker does not change that setting by itself.

The first launch is ad-hoc signed. If Gatekeeper blocks it, right-click LinkPicker in `/Applications` and choose Open.

## Build from source

You need **macOS 14** or later and **Xcode 16** or later, with the Swift toolchain. There are no third-party libraries.

```sh
git clone https://github.com/orknist/linkpicker.git
cd linkpicker
./scripts/build.sh
```

The script runs the tests, then writes `dist.noindex/LinkPicker.app`. Pass `--skip-tests` to rebuild the app only. The `.noindex` folder keeps that build out of Spotlight and Launchpad.

```sh
swift test
```

runs the automated tests without packaging the app.

To install that build for yourself:

```sh
./scripts/install.sh
```

This copies the app to `~/Applications/LinkPicker.app`, registers it with Launch Services, and opens it.

The zip attached to a GitHub release, and downloaded by the Homebrew cask, is:

```sh
./scripts/package-release.sh
```

That writes `dist.noindex/LinkPicker.zip` with `LinkPicker.app` at the top level, then prints its SHA-256.

## Make LinkPicker the default browser

LinkPicker never changes this setting silently. macOS asks you to confirm.

1. Open LinkPicker. Settings opens.
2. Choose **Set LinkPicker as Default Browser…** and confirm the system dialog.

Or open **System Settings → Desktop & Dock → Default web browser** and choose LinkPicker. Settings has a button that opens that pane.

After that, links from other apps are delivered to LinkPicker directly. A second application is not required.

If LinkPicker is missing from the list, quit it, open it again from `/Applications` (Homebrew) or `~/Applications` (the install script), and open **Diagnostics…** under Settings → Advanced. It should say `Registered for HTTPS: yes`.

## Use

The picker shows the link, the installed browsers, and a countdown. Click a browser, press 1–9, or choose **Copy URL**. Escape dismisses the current link. Shift-Escape dismisses the whole queue.

A browser marked **Default** is the system default. It is not selected for you. **Last** marks the previous choice when that setting is on, and it is not opened automatically.

If you do not touch the picker, the countdown keeps running and the link is discarded when it ends. One click stops the countdown for that link. Moving the pointer does not. The next queued link gets its own countdown. The choices are 3, 5, 8, and 15 seconds, or never.

Further links wait in a queue. A newer link does not replace the one on screen. The queue holds 20 links; anything beyond that is dropped.

## Brave

Profiles and containers are separate. See [docs/BRAVE.md](docs/BRAVE.md).

- A profile opens with Chromium’s `--profile-directory`.
- A container opens with Brave’s `--container=<name>` switch, together with the profile that container belongs to.
- **Temporary Container** uses `--temporary-container`.

The plain Brave button opens Brave normally and does not force a profile or a container. If macOS hides Brave's profile folder, add LinkPicker in System Settings → Privacy & Security → Full Disk Access with the + button, turn it on, then click Refresh. The app is not listed until you add it. LinkPicker does not invent profile names when that read is blocked.

## Settings

Settings live in the local preference domain `app.linkpicker.macos.settings`. There is no account, no sync, and no network request.

- **General** covers popup position, timeout, a test popup, and the default-browser actions.
- **Appearance** covers light, dark, or system, icons, the default-browser badge, the countdown, and compact or comfortable layout.
- **Browsers** refreshes the discovered list and remembers the last browser.
- **Rules** stores optional per-app rules.
- **Advanced** sets the log level, shows a redacted diagnostic report, and resets settings.

Per-app rules apply only when macOS includes the sending application on the link event. Otherwise LinkPicker shows the picker.

## Tests

```sh
swift test
./scripts/integration-test.sh
```

The integration script registers the built app, delivers a preview link and a Launch Services link, and checks that the system default browser did not change.

## Uninstall

Homebrew:

```sh
brew uninstall --cask linkpicker
```

Preferences stay until you zap them:

```sh
brew uninstall --cask --zap linkpicker
```

A build installed with `./scripts/install.sh` is removed with:

```sh
./scripts/uninstall.sh
```

That script also removes the login item, unregisters the bundle, and deletes `~/Applications/LinkPicker.app` and `/Applications/LinkPicker.app`. Neither path changes your default browser. If LinkPicker is still selected, choose another browser in System Settings.

## Limitations

See [docs/LIMITATIONS.md](docs/LIMITATIONS.md).
