<p align="center">
  <img src="docs/screenshots/icon.png" width="128" alt="Relinquish icon">
</p>

<h1 align="center">Relinquish</h1>

<p align="center">A Mac cleaner: it finds caches, logs, old app versions, developer leftovers and the traces of apps you removed, explains each find, and moves only what you pick to the Trash.</p>

---

## What it does

- **Finds what your Mac no longer needs:** caches, logs and crash reports, old copies left by app updaters, settings and data of apps you have removed, broken login items, and the leftovers of code editors, IDEs and build tools.
- **Details in every find:** each item says why it showed up, how big it is, and which of three groups it is in: **Safe to clean**, **Review first**, or **Left alone** (in use right now).
- **You pick, always:** nothing is ever selected for you. Before anything moves, a list shows every item you picked, and you can still untick any of them.
- **Undo:** items go to the Trash, not straight to deletion. **Restore** puts the last cleanup back until the Trash is emptied.
- **Secure by design:** macOS files, Mail, Messages, Keychains, iCloud and your projects are never scanned. Anything a running app is using is left alone, and every item is checked again right before it moves.
- **Uninstall apps:** remove an app together with its settings, caches, saved state, login items, background services and helpers. Drop an app on the window to pick it.

## What it scans

Select the areas to scan in the sidebar; your choice is saved.

| Area | What it finds |
|---|---|
| App caches | caches of apps, and cache folders inside their data |
| System caches | macOS caches that are rebuilt automatically and not in use |
| App logs | log folders of apps |
| System logs | macOS logs and crash reports |
| Old app versions | older copies an updater left next to the current version |
| Leftover settings | preference files of apps that are no longer installed |
| Leftover app data | data folders no installed app matches (always "Review first") |
| Leftover web data | cookies, web storage and saved windows of removed apps |
| Broken login items | login items that start a program that no longer exists |
| Developer tools | leftovers of code editors and IDEs, and build tool caches (see below) |
| Metal shader caches | compiled GPU shaders macOS keeps for each app; rebuilt when the app next draws, left alone while the app runs. The shared cache used by all apps is "Review first" |
| Device firmware | iPhone and iPad software updates (`.ipsw`) Finder or Apple Configurator downloaded; downloaded again when needed |
| Unfinished downloads | browser downloads that never finished (`.crdownload`, `.download`, `.part`, `.opdownload`) in your download folders; left alone while open or changed in the last day |
| Large files | big files in your home folder (500 MB or more; change it in the Scan menu) with when you last opened them, always "Review first"; skips Library, apps, Photos and Music libraries, virtual machines and cloud files not on this Mac |
| System-wide leftovers | leftovers of removed apps in `/Library`: caches, logs, data, settings, background services and helpers |

### Developer tools

| Tool | What it finds |
|---|---|
| VS Code, VS Code Insiders, VSCodium, Cursor, Windsurf, Antigravity, Trae, Kiro, Void, Positron | workspace state for project folders that no longer exist, code caches of older editor versions, extension versions the editor no longer uses, dictation runtimes |
| JetBrains IDEs, Android Studio | caches, logs and settings left by older IDE versions |
| Xcode | build products (DerivedData), Xcode's cache, previews, documentation and simulator caches, device symbols, archives |
| Sublime Text, Zed | Sublime's symbol index, tools Zed downloaded |
| Build tools | npm, pip, Homebrew, Gradle, Maven, Cargo, Go, Dart/Flutter, Bun, pnpm, CocoaPods |
| Docker | the size of Docker Desktop's disk, shown only: free it from Docker itself (`docker system prune`) |
| Other | Android emulators and system images, `~/.cache` folders, core dumps |

## Screenshots

<p align="center">
  <img src="docs/screenshots/results.png" width="840" alt="Scan results grouped into Safe to clean, Review first and Left alone, with five items ticked">
</p>

<p align="center">
  <img src="docs/screenshots/developer.png" width="840" alt="Developer tools: Xcode build products, an old PyCharm cache, the npm cache and workspace state of a deleted project">
</p>

<p align="center">
  <img src="docs/screenshots/confirm.png" width="520" alt="The confirmation list showing every picked item, its path and size, before anything moves">
</p>

<p align="center">
  <img src="docs/screenshots/recovered.png" width="840" alt="Space Recovered: the total recovered with items, cleanups and top category, a bar and share per category, and every cleanup">
</p>

<p align="center">
  <img src="docs/screenshots/uninstall.png" width="840" alt="Uninstall Apps: the app list, and an app with its bundle and data grouped, five items ticked">
</p>

## Requirements

**To run**
- macOS 13 Ventura or later

**To build**
- The Xcode Command Line Tools. The full Xcode app is **not** needed. To install them:

  ```bash
  xcode-select --install
  ```

## Installation

In Terminal, from this folder:

```bash
./build.sh install
```

This builds the app, installs it to the Applications folder in your home folder, and opens it. To only build, run `./build.sh`; the app is then in the `build` folder.

## How to use

1. **Check the areas** you want scanned in the sidebar. Hover an area to see what it covers. The **…** menu ticks all areas or goes back to the recommended ones.
2. **Press Scan** (⌘R). A bar shows the progress.
3. **Look through the results.** Click an area in the sidebar to see only its results, or use **Filter results**. Double-click an item, or use its menu, to show it in Finder.
4. **Tick what you want gone**, item by item or with **Select All** on a group.
5. **Press Move to Trash…**, check the list, and confirm.
6. Changed your mind? Use **Undo** in the banner, or **Restore** in the toolbar.

The **Trash** box at the bottom of the sidebar shows what is in the Trash. **Empty…** deletes it for good after you confirm; after that, earlier cleanups can no longer be restored.

## Uninstall apps

1. **Open Uninstall Apps** in the sidebar. Apps in your Applications folders are listed with their size and when you last used them. Search, or drop an app on the window.
2. **Pick an app.** Relinquish lists the app and everything it left: settings, caches, logs, saved state, web data, its sandbox container, login items, background services and helpers, also in `/Library`.
3. **Tick what should go** and press **Uninstall…**. The same confirmation list as for a cleanup shows every item before anything moves.

- Items that carry the app's id are marked **Safe to clean**; folders that only share its name are marked **Review first**. Folders another installed app also uses are not listed.
- While the app is running, its files are left alone; **Quit** closes it first.
- The app itself is moved first. If it cannot be moved, none of its data is touched, so no app is left half-uninstalled, and the banner says why.
- If the app comes with its own uninstaller, Relinquish points to it: vendor uninstallers can also remove drivers and system parts outside these folders.
- Apple's apps and Relinquish itself are not listed. **Restore** brings an uninstalled app back until the Trash is emptied.

## System-wide leftovers

This area is not in the recommended set. When a scan without it finds leftovers of removed apps in `/Library`, a bar under the results offers to include them: **Include … system items** ticks the area and scans again. Nothing is ticked for you, and no password is asked until you confirm a move.

Items in `/Library` belong to the system, so they show a lock (hover it: *Requires admin privileges*). When you move them, macOS shows its own password dialog once for the whole batch. Relinquish never sees your password, and cancelling the dialog moves nothing.

Each item is checked again with administrator rights right before it moves: it must still exist, no program may have files open inside it, and nothing in the Trash may already have its name. Nothing is ever overwritten. Restore puts these items back the same way.

## Permissions

**Permissions** in the sidebar shows what macOS lets Relinquish do, with a button to the matching System Settings page. Looking never makes macOS ask for anything.

| Permission | What it is for |
|---|---|
| Administrator account | moving system-wide items in `/Library`; from a standard account, an administrator's name and password are needed |
| Full Disk Access | reading folders macOS keeps private, and the Trash's size (optional) |
| App Management | uninstalling apps; macOS does not let apps check this one, so its state is not shown |
| Finder control | Empty Trash; macOS asks the first time |

## Privacy

- Everything happens on your Mac. Relinquish does not connect to the internet, and there is no analytics or tracking.
- It asks Finder to empty the Trash, so macOS asks once whether Relinquish may control Finder.
- Uninstalling an app needs macOS's App Management permission; macOS asks for it the first time.
- Items owned by the system move only after you approve the macOS password dialog.

## Troubleshooting

- **Some folders are skipped ("hidden by macOS privacy protection"):** macOS keeps a few folders private. To include them, add Relinquish in System Settings → Privacy & Security → Full Disk Access. This also lets it show the Trash's size.
- **An item stays under "Left alone":** the app it belongs to is running, or a program has a file open inside it. Quit that app and scan again.
- **Empty… says it may not control Finder:** allow Relinquish in System Settings → Privacy & Security → Automation, or empty the Trash from Finder.
- **Finder asks for a password when emptying the Trash:** system-wide items stay owned by the system while they are in the Trash.
- **Restore says an item is no longer in the Trash:** the Trash was emptied, or the item was moved out of it.
- **An app's data folder is left alone when uninstalling:** macOS protects some apps' data. Give Relinquish Full Disk Access to include it.
- **"macOS blocked moving the app":** macOS only lets apps you allow remove other apps. Allow Relinquish in System Settings → Privacy & Security → App Management. When the app itself cannot be moved, its data stays too, so nothing is left half-uninstalled.

## Uninstall

Quit Relinquish, then move it from the Applications folder in your home folder to the Trash. To also remove its cleanup history and settings, delete `~/Library/Application Support/Relinquish` and `~/Library/Preferences/app.relinquish.Relinquish.plist`.

## Disclaimer

Relinquish is provided as is, without warranty of any kind (see [LICENSE](LICENSE)). You use it at your own risk.

- Relinquish only suggests. You decide what to remove, so check every item before you confirm, especially those marked **Review first**.
- Items go to the Trash and can be restored, but **Empty…** deletes them permanently. Keep a backup of your Mac, for example with Time Machine.
- Removing caches, settings or apps can make an app forget its preferences or sign you out. The author is not responsible for any loss of data or other damage that results from using Relinquish.
- Relinquish is not affiliated with or endorsed by Apple or the makers of any app it mentions. App names and trademarks belong to their owners.

## Licence

MIT. See [LICENSE](LICENSE).
