# Novaria server guide

## One-time setup
1. Back up your project folder and your save folder (Project > Open User Data Folder).
2. Unzip `novaria_online.zip` into the project folder (next to `project.godot`). Replace the old `net.gd` if you added it.
3. Close and reopen Godot, so it loads the database add-on.
4. Project > Project Settings > Globals > Autoload: add `net.gd` as `Net`, below `Save` (skip if already there).
5. Open `apply_online_patch.gd` in the script editor and choose File > Run (Ctrl+Shift+X). The Output panel should say "Online update applied". If Godot says files changed, choose **Reload from disk**, not save. If it says "Nothing was changed", send me the message.
6. For phones: Project > Export > Android preset > turn on the **Internet** permission.

## Start the server (Windows)
1. Edit `start_server.bat` and set the path to your Godot `_console.exe`.
2. Double-click it. Allow it through the firewall on private networks.
3. It prints the port, your addresses and the **join code**. Keep the window open while people play.

## Connect
In the game: Online > account name (3-16 letters or numbers), password (6+), join code, server address > Connect. Then join a world.
- Your own PC: `127.0.0.1`
- Same Wi-Fi: your PC's IPv4 address
- The join code is only needed the first time, to create the account.
- Tell friends to use a password they use nowhere else. Traffic is encrypted, but the game does not yet verify the server's identity.

## Friends over the internet
- **Easiest:** a private network app such as Tailscale. You and your friends install it, you give them access to your PC, and they connect to your PC's Tailscale address. Check its current free plan limits.
- **Or:** forward **UDP 8910** on your router to your PC and give friends your public IP. This does not work on many home connections that share one public address.

Your PC must stay on and awake.

## Settings and data (`server_data/`)
| File | What it is |
|---|---|
| `novaria.db` | The database: accounts and worlds |
| `server.cfg` | Port, player limit, world limit, join code. Restart after editing |
| `server.key`, `server.crt` | Encryption keys. Keep private |
| `backups/` | A copy at every start and every hour (newest 24) |

Never upload `server_data` to GitHub (the patch adds it to `.gitignore`).

**Restore a backup:** stop the server, then copy the backup over `novaria.db`.

## Moving to paid hosting later
1. Rent a small Linux (x86_64) server and put the Godot 4.8 Linux program on it.
2. Stop your server. Copy the project folder, including `addons` and `server_data`, to the new machine.
3. Open UDP 8910 there, then run `GODOT=/path/to/godot sh start_server.sh`.
4. Friends change the server address. Accounts and worlds come with you.

## Not ready yet
- Online worlds are **look-only**: you can walk and see each other, but not break, place, farm, fish or drop.
- Inventory, gems, XP and shop purchases are still saved on each device.
- The server does not check movement.
