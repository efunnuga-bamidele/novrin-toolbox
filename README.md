# Novrin Toolbox

Small tools for the Mac in one menu-bar app. macOS 14 or later. The first tool is **Clip**, a clipboard history: press ⌃⌘V in any app, choose an item, and it is pasted.

- `macos/Sources/ClipCore`: Clip without its user interface.
- `macos/Sources/NovrinToolbox`: the app. It uses [novrin-kit](../novrin-kit), which must be in the folder next to this one.

```bash
cd macos && swift test
```

```bash
../novrin-kit/scripts/package-app.sh macos
```

## Privacy

- Nothing leaves your Mac. The app never goes online.
- The history is in `~/Library/Application Support/Novrin Toolbox`. Only your user account can read it, and backups skip it. It is **not encrypted**: another app running as you could read it.
- Copies that apps mark as secret or temporary, as password managers do, are never kept. Neither is anything copied in the apps listed under Settings. An app that does not mark its passwords must be added to that list.

## Permissions

- **Paste from Other Apps** (newer macOS versions): lets Clip see what you copy.
- **Accessibility**: only for pasting straight into the app you were using. Without it, Clip copies the item and you press ⌘V.

The app is not signed with an Apple developer certificate yet, so macOS may ask for both again after an update.

## Trying things out

A debug build keeps its data in the folder named by `NOVRIN_DATA` and watches the private pasteboard named by `NOVRIN_BOARD`, so it never touches your real clipboard history.
