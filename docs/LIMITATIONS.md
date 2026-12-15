# Known limitations

- LinkPicker accepts `http` and `https` only. Other schemes are rejected and are not opened.
- Surrounding whitespace is removed. The path, query, fragment, and percent-encoding are kept.
- One click in the picker stops the countdown for that link. It does not restart on later clicks. Moving the pointer does not count as a click. If you never touch the picker, the timer keeps running, then discards the link and shows the next queued one. Nothing is opened and the clipboard is left alone.
- A failed browser launch leaves the picker open and cancels the timer so you can choose another browser.
- The queue holds 20 links. Further links are dropped. Full URLs are kept in memory only until they are opened, copied, or discarded. They are not written to preferences or logs. Logs contain the scheme and host.
- The sending app is available only when macOS puts that process on the URL event. Some apps hand the link to Launch Services, and then the source is unknown. Rules do not run in that case; the picker is shown.
- Identical links delivered twice within 150 milliseconds are treated as one event. That covers the system delivering the same Apple Event through two callbacks.
- Browser discovery lists apps that handle `https` and look like browsers: a known browser bundle, an HTML or XHTML document type, the web-browsing user activity, or a browser-like name. Agent helpers, this app, and unrelated `https` clients such as chat apps are left out. Use Refresh if you install or remove a browser.
- Choosing a browser uses Launch Services for that app only. LinkPicker does not change the system default and does not also open the default browser.
- Brave container selection depends on Brave 1.93.2 or newer and on the container’s display name. See [BRAVE.md](BRAVE.md). If macOS blocks reading Brave's support folder, profile and container names stay empty until LinkPicker is added manually in Full Disk Access and the switch is turned on. The app does not appear in that list by itself. Opening Brave itself still works.
- Login launch uses `SMAppService` and is reliable after the app is installed in `~/Applications` or `/Applications`.
- The app is ad-hoc signed by the build script. Gatekeeper may ask you to confirm the first launch. Right-click the app and choose Open if macOS blocks it.
- LinkPicker runs only while Settings or the picker is open. Closing the last window quits the app. Launchpad opens Settings. A clicked link opens the picker and does not open Settings.
- Setting the default browser always goes through the system confirmation dialog. On current macOS, LinkPicker requests `http` and then `https`. It does not also set the HTML content type, which was producing a second prompt.
- There is no account, telemetry, or network use.
