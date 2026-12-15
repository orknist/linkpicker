# Brave profiles and containers

LinkPicker treats these as different things, because Brave does.

## Profiles

A profile is a Chromium user-data directory such as `Default` or `Profile 1`. Brave stores the display names in:

`~/Library/Application Support/BraveSoftware/Brave-Browser/Local State`

under `profile.info_cache`. The folder name comes from Brave’s `CrProductDirName` (`BraveSoftware/Brave-Browser` for the stable app). Beta, Nightly, and Dev builds use their own product directory when that key is present.

Choosing a profile launches Brave with one extra argument:

```text
--profile-directory=Profile 1
```

That is the switch Brave documents for selecting a profile directory. It does not select a container. The original URL is a separate argument. LinkPicker does not build a shell command.

Guest and other ephemeral profiles are hidden. Directory names that contain a path, `..`, or a leading `-` are ignored so a profile record cannot add extra flags.

## Containers

A Brave container is a separate cookie and storage partition inside a profile. Containers are stored per profile in `Preferences` at `brave.containers.list`, with `id`, `name`, `icon`, and `background_color`.

Brave’s own command-line support, added in Brave 1.93.2, is:

```text
--container=Work
```

The value is the container **name**, not the id. Brave resolves the name with its first match if two containers share a name. LinkPicker passes the name it read from preferences and always pairs it with `--profile-directory` for the profile that owns that list, so the container is not opened in whichever profile Brave last focused.

Temporary containers use the switch added in Brave 1.95:

```text
--temporary-container
```

Chromium-aligned version numbers such as `159.1.101.63` are newer than those releases, so both switches are offered. On a Brave build older than 1.93.2 the container section is hidden. The plain Brave button still works.

## How the process is started

A normal browser click uses Launch Services `open(urls:withApplicationAt:)`. That sends the URL to the selected app once and does not change the system default browser.

A profile or container click uses `openApplication(at:configuration:)` with `createsNewApplicationInstance = true` and the flags in `arguments`. Brave’s own documentation uses `open -n --args` for the same reason: a new process is required for the running browser to see the flags. Brave then hands the URL to the already running instance and the extra process exits. LinkPicker does not also send the URL through the normal open-document path, which would open it twice.

## Folder access

On current macOS, reading another application's support folder can fail with `NSCocoaErrorDomain` 257 (`NSFileReadNoPermissionError`) even when LinkPicker is not sandboxed. The plain Brave button does not need that folder. Profile and container names do.

Choosing the Brave folder in a file panel does not grant this read. macOS still returns `NSCocoaErrorDomain` 257. The permission that works is Full Disk Access.

**Full Disk Access…** in Settings → Browsers opens that pane and reveals LinkPicker in Finder. The app does not appear in the list by itself. Click +, select that app, and turn it on. Quit LinkPicker, open it again, then choose Refresh. LinkPicker reads only `Local State` and each profile's `Preferences`.

LinkPicker is ad-hoc signed. Rebuilding it changes the signature, so Full Disk Access has to be granted again for the new copy.

Reset Settings removes the bookmark. Uninstall deletes the preferences domain. Neither action changes the system default browser.

## What is not claimed

- `--profile-directory` does not choose a container.
- Container discovery reads Brave’s local preferences. If those files cannot be read, the Brave button still opens Brave and the profile menu stays empty. LinkPicker does not invent profile or container names.
- Duplicate container names follow Brave’s first-match behavior.
- Installed PWAs launched from their own Dock shortcuts do not receive these flags. That is a Brave limitation. LinkPicker launches Brave itself.
- There is no separate container API for Safari profiles or Firefox Multi-Account Containers.
