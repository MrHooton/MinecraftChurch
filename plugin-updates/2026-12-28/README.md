# Bedrock access update — 2026-12-28

This is a staged binary update for the reported Paper 26.1.2 server, not a configuration deployment. The repo deliberately ignores all JARs and its FTP workflow explicitly excludes them. Keep that protection: use the verified artifact or run the downloader in a fresh staging directory. Nothing here touches the server, changes authentication, or modifies Denizen, permissions, WorldGuard, worlds, keys, or user data.

## Reviewed release set

| Plugin | Previous evidence | Pinned replacement | Purpose |
| --- | --- | --- | --- |
| Geyser-Spigot | 2.12.1-b1284 (Nov 3 log) | 2.13.0-b1358 | Bedrock 26.40–26.71; Java 26.4.1 emulation |
| Floodgate | Exact live version unknown | 2.2.5-b143 | Bedrock authentication and identity |
| ViaVersion | Nov 3 log advertised 5.12.2 as an available update (installed version unknown) | 5.13.2 | Java 26.4.1 client protocol support on older Paper |
| ViaBackwards | Installed version unknown; prior deployment noted 5.8.0 obsolete | 5.13.2 | Keep compatible with ViaVersion and older Java clients |
| MCXboxBroadcast Geyser extension | build 162 (Nov 3 log) | build 167 | Xbox/Switch friend discovery; release adds 26.70 |

Sources: [Geyser downloads and supported versions](https://geysermc.org/wiki/geyser/supported-versions/), [Geyser build 1358 metadata](https://download.geysermc.org/v2/projects/geyser/versions/2.13.0/builds/1358), [Floodgate build 143 metadata](https://download.geysermc.org/v2/projects/floodgate/versions/2.2.5/builds/143), [ViaVersion 5.13.2](https://github.com/ViaVersion/ViaVersion/releases/tag/5.13.2), [ViaBackwards 5.13.2](https://github.com/ViaVersion/ViaBackwards/releases/tag/5.13.2), [MCXboxBroadcast 167](https://github.com/MCXboxBroadcast/Broadcaster/releases/tag/167). Previous evidence: [Switch repairs](../../docs/SWITCH_ACCESS_REPAIRS.md). Geyser and Floodgate publish snapshot builds; these are exactly pinned official builds, not a moving latest URL.

The five binaries were downloaded from official publishers and passed each publisher's SHA-256 checksum, ZIP CRC, and plugin/extension descriptor checks on 2026-12-28. The exact live plugin inventory is not tracked; use the startup log or Apex file manager to confirm installed versions. Geyser states that older Bedrock builds are unsupported and that ViaVersion is required when the Java server cannot accept Geyser's emulated Java protocol. The extension advertises API 2.12.2; compatibility with this Geyser build and Switch friend joining still require a live test (its release notes explicitly mention 26.70, not 26.71). No live server was tested.

Other plugins (including ProtocolLib, SkinsRestorer, Citizens, Denizen, Multiverse and WorldGuard) were intentionally not changed in this connection-repair set. Their installed versions and compatibility must be confirmed separately from the live server; changes to child-safety enforcement should not be bundled into a protocol update.

## Produce the installation bundle

Run from the repository root (Python 3.11+ and curl):

```sh
python3 plugin-updates/2026-12-28/stage.py --output /tmp/minecraft-church-bedrock-2026-12-28
```

On Windows use a new output path like `bedrock-update-staging` outside the active server. The bundle contains `plugins/` with the four Paper plugins and the nested Geyser extension, a manifest, checksums and this readme. Every download is pinned and verified; failure leaves no completed bundle. Never run the download script on top of the server's existing plugins folder.

## Deployment sequence (manual, after approval)

1. Confirm Apex is using the expected Paper version and supported Java runtime. Export the latest startup log and list the live plugin and extension JARs; if they already match this set, stop and diagnose instead of downgrading. Back up the server, especially existing plugin JARs, Geyser/Floodgate configuration and key files, and Xbox authentication data.
2. Stop the server. Move (do not merely rename in-place) the old Geyser, Floodgate, ViaVersion, ViaBackwards and MCXboxBroadcast JARs to a backup directory **outside** the active plugins and extension directories. Keep exactly one active JAR for each plugin. Do not indiscriminately delete other files.
3. Upload the four JARs in the bundle's `plugins/` to Apex's `plugins/`. Upload `MCXboxBroadcastExtension.jar` to `plugins/Geyser-Spigot/extensions/`, **not** the top-level plugins directory. Do not overwrite config directories, Floodgate keys, Xbox token cache, or the server JAR.
4. Start the server and inspect the logs for the five expected versions, duplicate-plugin errors, Geyser listener startup and Floodgate/MCXboxBroadcast authentication. Do not apply the repository's dated Geyser or Xbox configuration copies: the November repair already noted that they predate live updates. Preserve auth type, port, player prefix and live signaling configuration.
5. Check Java login, then direct Bedrock login from an approved account, then Nintendo Switch/Xbox friends discovery. Confirm the approved player gets the normal lobby arrival and existing verification/supervision protections. If direct Bedrock succeeds but Switch discovery fails, isolate the broadcast extension and check its logs, API version and session connectivity. Do not bypass Floodgate or the church's safety controls to make a connection work.
6. If login or safeguarding fails, stop, remove these new JARs, restore the backed-up JARs and any changed data/config from that same backup, then restart and retest. Keep the old binary set until the new set is proven.

The existing config deployment workflow still cannot upload JARs. The separate artifact build has no FTP secrets, deployment or server restart step.
