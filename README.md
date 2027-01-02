# sbx: use your proxy subscription from Terminal

If you use **Throne, v2rayN, or v2rayNG**, you can use the same subscription URL with `sbx` on macOS or Linux. Instead of opening an app, you type commands to connect, test servers, and switch between them. You don't need to write a config file.

`sbx` runs **instead of** your usual app. It doesn't read the app's profiles or change its settings. You'll need your provider's subscription URL or a text file of server links.

| In your app | In Terminal, from the `sbx-tools` folder |
| --- | --- |
| Import or update a subscription and connect | `./sbx start 'YOUR_SUBSCRIPTION_URL' --country none` |
| See which server is selected | `./sbx now` |
| Test server latency | `./sbx ls` |
| Select a server by name | `./sbx use 'Warsaw'` |
| Let the app choose a server | `./sbx use auto` |
| Disconnect | `./sbx stop` |

## Setup

**Set it up yourself:** follow the instructions below. You don't need an agent.

**Use an agent:** ask it to follow the [portable `sbx-install` skill](docs/skills/sbx-install/SKILL.md) and this README from your checkout. If your agent supports Agent Skills, you can also install the `sbx-install` directory in its configured skills location. No Pi commands are required. Pi users can also use the existing [`/skill:sbx-setup`](.agents/skills/sbx-setup/SKILL.md).

### Install dependencies

`sbx` uses [Xray-core](https://github.com/XTLS/Xray-core) by default. This is the program that makes the connection. You only need one such program, so skip the optional sing-box setup unless you want to use it instead.

#### macOS

Open Terminal. If you don't have [Homebrew](https://brew.sh/), install it first. Then run:

```sh
brew install xray python jq git
xray version
```

#### Linux

Use a system with systemd. Install Xray and its GeoIP data using your distro package or [Xray-install](https://github.com/XTLS/Xray-install). `sbx` supports both the Arch service with `-confdir /etc/xray/` and the upstream service with `-config /usr/local/etc/xray/config.json`. For the other tools, on Debian or Ubuntu run:

```sh
sudo apt install git python3 bash curl jq iproute2 bsdextrautils
xray version
```

On other distributions, install the equivalent packages. You'll need Python 3.8 or newer, `ip` and `column`. For system-wide mode, the Xray service needs access to `/dev/net/tun` and the `CAP_NET_ADMIN` permission.

### Get sbx (both platforms)

Check the version printed by `xray version`. System-wide TUN mode needs **Xray 26.11.9 or newer**. If yours is older, upgrade it or choose proxy mode below.

```sh
git clone https://github.com/vahn-gh/sbx-tools.git
cd sbx-tools
```

Run the rest of the commands from this folder. The `./` means “run the file in this folder.” If you already downloaded the project, open Terminal in its folder instead of downloading it again.

## Connect for the first time

1. Copy your **subscription URL** from your provider or your app's subscription settings. Treat it like a password: don't paste it into agent chat, screenshots, or shared logs. Commands you type may be saved in shell history. If you already have a private text file of server links or a saved subscription response, you can pass its path instead of the URL. Keep that file outside the repository and readable only by you.
2. If you're replacing an active VPN or proxy app, disconnect it and turn off **TUN** and **System Proxy** in that app before switching. If you depend on it for the current connection, plan the switch before disconnecting.
3. Choose one connection mode below. Replace `YOUR_SUBSCRIPTION_URL` with the link (or private file path), keeping the single quotes.

**Before either command:** `sbx start` validates a new config, then **replaces the selected service's config and restarts the service**, even in proxy mode. Back up any existing config first; see [service paths](#service-config-paths). Run `sbx` as your normal user and enter your administrator password if `sudo` asks.

**Proxy mode** is a good first test if you don't want to change system routing. Only apps you configure will use it:

```sh
./sbx start 'YOUR_SUBSCRIPTION_URL' --mode proxy --country none
```

See [proxy endpoints and verification](#connect-only-selected-apps) to configure an app or test from Terminal.

**TUN mode** routes traffic system-wide without per-app proxy settings:

```sh
./sbx start 'YOUR_SUBSCRIPTION_URL' --mode tun --country none
```

`--country none` means no country gets a special bypass. Private network addresses still connect directly. **If you omit `--country`, Russian domains and IP addresses bypass the proxy.** Closing Terminal does not disconnect either mode.

### Check the connection

Run `./sbx now` in either mode. To check **TUN mode**, also run:

```sh
curl --noproxy '*' https://ipinfo.io/ip
```

The first command shows the server selected for new connections. For example, `auto -> vless | PL / Warsaw` means automatic selection picked Warsaw. If you see `(fallback)`, Xray is using the first server until one passes its checks.

The second command shows the public IP a website sees through your system connection. Compare it with the result of the same command while disconnected. You can also open an IP-checking site in your browser to check that app specifically.

### Disconnect or refresh your subscription

```sh
./sbx stop
```

This stops the service but keeps its config on disk; it does not restore a previous config. On macOS, `start` also turns on automatic connection at boot and `stop` turns it off. On Linux, the service keeps its existing startup setting. If you configured an app for proxy mode, clear its proxy settings after stopping.

To reconnect or fetch an updated server list, run the same `./sbx start` command again, including your options. Xray starts in automatic selection mode each time.

## Choose a server

Run `./sbx ls` and wait for the sorted results. Here's an example:

```text
82    vless | PL / Warsaw
146   trojan | DE / Berlin
dead  vmess | NL / Amsterdam
```

The number is the response time in milliseconds. Lower means a quicker response, not necessarily faster downloads. `dead` means the test failed this time. Testing doesn't switch servers or confirm that your browser is using the tunnel.

To pick the first server in this example, copy its name without the number:

```sh
./sbx use 'vless | PL / Warsaw'
./sbx now
```

A short name like `./sbx use 'Warsaw'` works too. `sbx` looks for an exact match first, then takes the first name containing your text. Use the full name if several servers share a city. To switch back to automatic selection, run `./sbx use auto`.

For long server lists, you can narrow down the test or retry failed servers:

```sh
./sbx ls --country PL
./sbx ls --country PL --protocol hysteria2
./sbx ls --retries 2
```

`ls --country PL` looks for `PL` or 🇵🇱 in the server name. It doesn't check the server's physical location. `--protocol` matches the connection type, such as `vless`, `trojan`, or `hy2` (short for `hysteria2`). Both filters ignore case. Retries only repeat failed tests.

## Choose what goes through the proxy

### Bypass sites in one country

**`start --country` decides which traffic goes direct. It doesn't choose a server.** For example, to use a Polish server but connect directly to German sites:

```sh
./sbx start 'YOUR_SUBSCRIPTION_URL' --country de
./sbx use 'Warsaw'
```

Replace `Warsaw` with a name from your own list. Private IP addresses always bypass the proxy.

| Option on `start` | What connects directly in addition to private addresses |
| --- | --- |
| `--country none` | No country-specific bypass |
| `--country ru` (default) | `.ru`, `.рф`, and Russian IP addresses |
| `--country de` | `.de` and German IP addresses |

You can use another two-letter country code. For example, `gb` also covers `.uk`. Xray checks domain endings for website names and GeoIP for IP destinations. It doesn't look up a website's IP just to decide whether to bypass the proxy.

**TUN is not a kill switch.** If the tunnel stops, apps may connect directly. Xray leaves your system DNS settings unchanged, so DNS requests can still go directly to a local resolver. It also uses direct DNS over HTTPS to look up proxy server names.

### Connect only selected apps

If you only want to proxy a browser or another app with its own proxy settings, use **proxy mode** instead of TUN:

```sh
./sbx start 'YOUR_SUBSCRIPTION_URL' --mode proxy --country none
```

In that app's proxy settings, choose **one** of these Xray options:

| Type | Host | Port |
| --- | --- | --- |
| SOCKS5 | `127.0.0.1` | `2080` |
| HTTP | `127.0.0.1` | `2081` |

`sbx` doesn't turn on your system proxy. Apps you haven't configured keep using their usual connection. To test SOCKS5 explicitly:

```sh
curl --noproxy '' --proxy socks5h://127.0.0.1:2080 https://ipinfo.io/ip
```

After `./sbx stop`, turn off the proxy in the app too, or it may no longer be able to connect.

## Troubleshooting

| Problem | What to check |
| --- | --- |
| I have a `vless://` link, not a subscription URL | Save it in a private text file outside the project. Pass the file's path to `sbx start` instead of a URL. You can put multiple links in the file, one per line. |
| `no usable servers left` | Use a plain or Base64-encoded list of share links, not a provider login page, app backup, or Clash YAML file. Check the `skip:` messages for unsupported links. |
| `./sbx` says “No such file or directory” | Open Terminal in the folder containing `sbx` and `sb-gen.py`. Keep the project files together. |
| `ls` shows working servers but my IP hasn't changed | Check whether you started in proxy mode, whether your destination bypasses the proxy, and whether another VPN or system proxy is still on. Try selecting a working server and repeat the IP check. |
| `now` or `use` can't reach the service | Run your `start` command again. If you started sing-box, include `--core sing-box` on every command. Ports `9090` and `9091` are for control commands, not browser proxy settings. |

Supported link types: VLESS, VMess, Trojan, Shadowsocks, and Hysteria2. Some options within these formats depend on the core. `sbx` reports unsupported links and skips them.

## Optional: use sing-box instead of Xray

Install [sing-box](https://sing-box.sagernet.org/installation/package-manager/) 1.12 or newer (tested on 1.14). On macOS, use `brew install sing-box`. On Linux, install the package with its `sing-box.service` systemd unit.

Stop Xray first if it's running. Then use `--core sing-box` on each command:

```sh
./sbx start 'YOUR_SUBSCRIPTION_URL' --core sing-box --country none
./sbx now --core sing-box
./sbx ls --core sing-box
./sbx use auto --core sing-box
./sbx stop --core sing-box
```

Alternatively, `export SBX_CORE=sing-box` makes sing-box the default for the current terminal session. An explicit `--core` overrides it. In proxy mode, sing-box accepts both SOCKS5 and HTTP on `127.0.0.1:2080`.

For a country bypass, sing-box needs a file listing that country's IP ranges. Skip this step with `--country none`. For the default `ru` bypass, run:

```sh
sudo mkdir -p /etc/sing-box
sudo curl -fL -o /etc/sing-box/geoip-ru.srs https://raw.githubusercontent.com/SagerNet/sing-geoip/rule-set/geoip-ru.srs
```

For another country, replace `ru` in both filenames. Xray uses its own `geoip.dat` instead.

## Optional: run the macOS menu bar app

The menu bar app requires macOS 13 or later. macOS handles administrator authorization when needed. The app never asks for or stores your password itself.

Xcode bundles this checkout’s `sbx` and its Python files in `sbx.app/Contents/Resources/CLI/`. Setup, status, server selection, and tunnel tests always use that copy. Updating the app updates its CLI without touching a separate command-line installation.

1. Open [`apps/macos/sbx.xcodeproj`](apps/macos/sbx.xcodeproj) in Xcode. Build and run the **sbx** scheme for **My Mac**.
2. Click the retro TV in the menu bar, then **Set Up** inside the green screen. [Setup](apps/macos/sbx/Setup.command) continues in Terminal even after the panel closes.
3. Review the prompts before approving installation of missing prerequisites: Homebrew, Xray, Python 3, and jq. Setup doesn't download `sbx` or change your shell profile.
4. Setup checks for an existing sbx-managed Xray config. For a new connection, choose [TUN or proxy mode](#connect-for-the-first-time) and a [country bypass](#bypass-sites-in-one-country), then enter your subscription URL or absolute file path at the hidden prompt. **Starting Xray enables it at boot.** Setup backs up any config it replaces under `~/Library/Application Support/sbx/`. Treat backups as private.
5. Reopen the panel after setup reports success. If you cancel or setup fails, click **Set Up** to retry.

Each opening runs the bundled `sbx status --json --core xray`. The panel marks the current manual, automatic, or fallback server. `CORE` reports Xray service state and `TUN` reports the service's tunnel interface. `TUN ?` means the app couldn't verify Xray’s tunnel interface; it may still be active. Hover over the indicators for details. Neither indicator proves that an app's traffic uses the proxy.

Setup saves just tunnel names, the fallback name, and config file metadata in a private `~/Library/Application Support/sbx/tunnels.json`. The list remains available when Xray stops. After a config change, **Refresh List** may request administrator permission in Terminal to rebuild this index. It doesn't start Xray, replace the config, or test tunnels.

### Connect and switch servers

- **Power** requests macOS administrator authorization to start or stop the installed Xray service. Starting enables startup at boot; stopping disables it. Cancel to leave the service unchanged. If a standalone Homebrew command removed the service definition, click **Set Up** to restore it using your existing configuration.
- Opening the panel and switching servers require no administrator password. The panel stays open through authorization prompts. Click the menu bar icon again or press Escape while the panel has focus to close it. Quitting the app does not disconnect Xray.
- While stopped, click a tunnel to mark it **NEXT**. Click it again to clear it. This choice survives closing the panel, not quitting the app. Xray starts in automatic mode and may route through another server until the local API accepts the switch.
- While running, click a row to select that exact server for new connections. The filled arrow shows the observed selection, not the requested one. If a switch fails, check the selection and retry the row. Xray may still be running.
- While Xray is running and TUN status is known, click **TUN ON** or **TUN OFF** to switch modes. macOS requests administrator approval, then Xray restarts in automatic server selection mode. The switch persists across restarts. Turning TUN off leaves the local proxy available but stops system-wide routing through Xray.
- The yellow **TUN** lamp lights only when Xray owns a tunnel interface. Green **CONNECTED** indicates a running core with a known selection, and red **ERROR** indicates a failed or unconfirmed action. Power and TUN diagnostics are saved in `~/Library/Logs/sbx.log`.

### Test tunnels from the menu bar

Click **Test** to choose which tunnels to measure. If your config is protected, macOS asks for authorization to read it. The probe runs as your normal user. Testing does not switch servers or restart Xray. The list scrolls to the top when testing starts, and the count disappears when the run completes. `FAILED` means an individual tunnel didn't pass this time. Click **Sort** to switch between **Sort ↓** (fastest first, failures last) and **Sort ↑** (failures first, then slowest first). Click **Test** again to start another run. Sorting and reopening the panel bring the active or queued tunnel into view. Quitting the app stops an ongoing test, not the managed service.

For scripts, `./sbx ls --core xray --jsonl` streams one JSON object per line: `start` with `total`, then `result` with `name` and `latency` (integer milliseconds or `null`), then `complete` on success. This is a single pass without retries. The standalone command may ask for `sudo` to read the config. Plain `./sbx ls` still prints a sorted table.

If the app is unavailable, you can still [disconnect](#disconnect-or-refresh-your-subscription) with `/Applications/sbx.app/Contents/Resources/CLI/sbx stop --core xray` in Terminal. This may remove the service definition; use **Set Up** to restore it.

## Advanced reference

<details>
<summary>Run sbx from any folder</summary>

From the project folder, create shortcuts to the scripts:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/sb-gen.py" ~/.local/bin/sb-gen
ln -s "$PWD/sbx" ~/.local/bin/sbx
chmod +x sb-gen.py sbx
export PATH="$HOME/.local/bin:$PATH"
```

Add the `export` line to `~/.zshrc` or `~/.bashrc` to keep it for new sessions. You can now type `sbx` instead of `./sbx` and `sb-gen` instead of `./sb-gen.py`.

</details>

<details>
<summary>Filter servers during import or generate a config without starting a service</summary>

Unlike `ls` filters, `--include` and `--exclude` change which servers are available to use. Both `sbx start` and `sb-gen.py` accept case-insensitive regular expressions matched against the displayed server name plus its host. Exclusions run last.

```sh
./sbx start ./servers.txt --country none --include 'cdn|PL /' --exclude 'hysteria2'
```

To generate a config without installing it, use `sb-gen.py`. Unlike `sbx`, it defaults to **sing-box**. Both default to TUN mode. Generated files contain credentials, so keep them private. Stop any running core before launching another manually.

```sh
./sb-gen.py --core xray --country none ./servers.txt > xray.json
xray run -test -config xray.json
sudo xray run -config xray.json
```

For sing-box in local proxy mode without changing desktop proxy settings:

```sh
./sb-gen.py --mode proxy --no-system-proxy --country none ./servers.txt > config.json
sing-box check -c config.json
sing-box run -c config.json
```

For sing-box TUN mode, omit `--mode proxy --no-system-proxy` and run `sudo sing-box run -c config.json`. The generator's `--cache PATH` overrides the sing-box cache location: `/etc/sing-box/cache.db` for TUN or `~/.cache/sing-box/cache.db` for proxy mode.

</details>

### Service config paths

`sbx start` checks the generated config before using `sudo` to install it and restart the selected service. Xray commands that read the installed config may also ask for `sudo`.

| Platform | Service | Config replaced by `start` |
| --- | --- | --- |
| macOS | Root Homebrew service | `$(brew --prefix)/etc/<core>/config.json` |
| Linux | `xray.service` | The file from the unit’s `-config` option, or `sbx.json` inside its `-confdir` directory |
| Linux | `sing-box.service` | `/etc/sing-box/config.json` |

If the Xray unit uses `-confdir`, `sbx start` refuses to install its config alongside other config files. Xray would otherwise merge them with the managed config.

On Linux, sing-box stores `cache.db` in the service’s working directory (`-D`), not in `/etc/sing-box/`.

<details>
<summary>Automatic server selection</summary>

Both cores check servers every three minutes against `https://www.gstatic.com/generate_204`. Xray uses the lowest measured latency for `auto`. Its manual selection lasts until `use auto` or a restart. `sbx ls` tests Xray servers in a separate temporary instance.

Sing-box saves the selection in its cache. Its `proxy` selector defaults to the `auto` URL test group with a 100 ms tolerance. The generated sing-box DNS settings use IPv4 only, local DNS for bypassed country domains, and DNS over HTTPS to `1.1.1.1` through the proxy for other domains.

</details>

<details>
<summary>Test settings, control ports, and terminal output</summary>

| Variable | Default | Meaning |
| --- | --- | --- |
| `SBX_CORE` | `xray` | Core used by `sbx` unless `--core` is set |
| `SBX_XRAY_API` | `127.0.0.1:9091` | Xray gRPC control address |
| `SBX_API` | `http://127.0.0.1:9090` | sing-box Clash API address |
| `JOBS` | `16` | Servers tested in parallel |
| `DELAY_TIMEOUT_MS` | `15000` | Test timeout in milliseconds |
| `CURL_MAX` | Timeout + 2 seconds | Maximum time curl waits per test, in seconds |

```sh
JOBS=32 DELAY_TIMEOUT_MS=5000 ./sbx ls --retries 2
```

`sbx ls` sends progress to stderr and sorted results to stdout. Use `./sbx ls 2>/dev/null | head` for just the top results. Set `SBX_COLOR=always` to keep colors in logs, or `SBX_COLOR=never` or `NO_COLOR=1` to disable them. Generated JSON is always plain text.

</details>
