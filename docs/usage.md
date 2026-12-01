# Using Upkeep

Open a tool from the menu bar, or choose **Open Upkeep…** to find it in Settings.

[Cleaner](#cleaner) · [Uninstaller](#uninstaller) · [Homebrew](#homebrew) · [Caffeinate](#caffeinate) · [Clean Keys](#clean-keys) · [Keyboard shortcuts](#keyboard-shortcuts)

## Cleaner

Scan for caches, logs, old installers, project build artifacts, and other reclaimable files. Results show paths and estimated sizes so you can choose individual items or entire categories. **Recommended** restores the default selection.

Caches associated with running apps and items requiring extra review start unchecked. Cleanup sizes are estimates of the space you may reclaim.

**Review Cleanup… → Delete Files permanently deletes the selected files.** Administrator-only items start unchecked. If you select them, Upkeep processes user files before asking for administrator authorization; canceling that prompt leaves completed deletions in place.

<details>
<summary>What does Cleaner scan?</summary>

| Area | Examples |
| --- | --- |
| Developer tools | Xcode DerivedData, simulator caches, Homebrew caches, and language or build-tool caches. |
| Browsers and apps | Browser caches, Electron code and GPU caches, user app caches, and selected app-specific cache folders. |
| macOS and Apple apps | Quick Look thumbnails, icon services, Safari previews, and selected Apple app data. |
| Projects | Build artifacts such as `node_modules`, `target`, `.build`, `Pods`, and `.venv`, matched to nearby project markers. These start unchecked. |
| Leftovers and diagnostics | Orphaned app files, application logs, crash reports, saved state, and older temporary files. |
| Installers and Trash | Older disk images and installer packages, plus Trash contents. These start unchecked. |
| System locations | Allowlisted system caches, logs, and temporary files requiring administrator authorization. |

Only categories with results appear. Larger or harder-to-replace data can carry a holdback reason and start unchecked. The engine revalidates selected paths before deletion and protects sensitive locations, including Keychains, SSH data, Mail stores, and Messages attachments.

</details>

## Uninstaller

Browse apps in **Applications** and **~/Applications**, including their immediate subfolders. Select **Review…** to see the app bundle alongside related preferences, caches, logs, support files, containers, and launch agents. Adjust the selection before removal.

- **Move to Trash** attempts to quit the app and moves its bundle and selected user leftovers to Trash.
- **System leftovers** require administrator authorization and are permanently deleted. Declining authorization can leave these behind after user files have moved to Trash.
- **Uninstall with Homebrew** is available for detected casks. Homebrew can remove files declared by the cask beyond the checked paths.

For some security, VPN, and device-management apps, Upkeep recommends the vendor’s official uninstaller to handle components such as system extensions and background services.

## Homebrew

Search formulae and casks in the floating window, or browse them in **Settings → Homebrew**. Switch between **Installed**, **Formulae**, **Casks**, and **Upgrades**.

Install, upgrade, or uninstall packages; upgrade available packages together from Settings. The floating window’s **⌘K** actions menu also offers formula pinning, install-command copying, and homepage links where available. Follow command output in **Homebrew → Activity**.

Search uses a local catalog and a Rust index. Package operations use your existing Homebrew installation. **Refresh Catalog** runs `brew update`; **Run Diagnostics** runs `brew doctor`.

## Caffeinate

Keep your Mac awake for **15 minutes to 2 hours**, or choose **Until Stopped** in Settings. Pick **Mac & Display** to keep the screen awake too, or **Mac Only** to allow display sleep. You can stop an active session or add 30 minutes to a timed session from Settings.

On macOS 27, adjust the duration directly in the menu bar. On macOS 26, use the menu’s one-hour start command or open Settings for duration controls.

**Keep Awake With Lid Closed** is an optional setting. It asks for administrator approval to install a helper that disables system sleep during a session and restores the previous behavior when the session ends or Upkeep disconnects.

## Clean Keys

Temporarily lock keyboard input for **30 seconds, 1 minute, or 2 minutes** while you clean. Enable **Dim Screen** to see smudges more easily, and **Lock Pointer & Trackpad** to block pointer input too.

Grant Upkeep **Accessibility** access in **System Settings → Privacy & Security → Accessibility** before starting.

**To unlock early:** hold **⌘ + Esc** for one second, or press **⌘** six times.

## Keyboard shortcuts

| Where | Shortcut | Action |
| --- | --- | --- |
| Upkeep menu or active app | <kbd>⌘</kbd> <kbd>,</kbd> | Open Settings. From floating search, open Homebrew Settings. |
| Settings | <kbd>⌘</kbd> <kbd>F</kbd> | Find a setting and jump to it. |
| Settings | <kbd>⌘</kbd> <kbd>[</kbd> / <kbd>⌘</kbd> <kbd>]</kbd> | Navigate back or forward. |
| Floating Homebrew search | <kbd>⌘</kbd> <kbd>1</kbd>–<kbd>4</kbd> | Switch between Installed, Formulae, Casks, and Upgrades. |
| Floating Homebrew search | <kbd>↑</kbd> / <kbd>↓</kbd> | Move through results. |
| Floating Homebrew search | <kbd>⌘</kbd> <kbd>K</kbd> | Open package actions. |
| Floating Homebrew search | <kbd>Esc</kbd> | Clear the query and scope; close the window when both are clear. |
| Clean Keys | Hold <kbd>⌘</kbd> + <kbd>Esc</kbd> for 1 second | Unlock input early. Pressing <kbd>⌘</kbd> six times also unlocks. |

## Updates

Use **Check for Updates…** to check manually, then **Install & Relaunch** to install an available release. Automatic checks are enabled by default and run on launch or when Settings opens if six hours have elapsed since the previous check. Change this in **About & Updates**. The updater verifies the extracted app’s code signature before attempting to replace and relaunch it.

[Back to the README](../README.md)
