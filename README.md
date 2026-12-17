# proxy

Run [Xray-core](https://github.com/XTLS/Xray-core) or [sing-box](https://sing-box.sagernet.org/) on macOS or Linux from a VLESS/VMess/Trojan/Shadowsocks/Hysteria2 subscription.

| Script      | What it does                                                                 |
| ----------- | ---------------------------------------------------------------------------- |
| `sb-gen.py` | Generates a config from a URL or local subscription file. |
| `sbx`       | Starts and stops either core, tests servers, and switches the active server. |

## Requirements

- Xray-core (the `sbx start` default; TUN requires 26.11.9 or newer):
  - macOS: `brew install xray`
  - Linux: the [Xray-install systemd setup](https://github.com/XTLS/Xray-install) with the default config path and GeoIP data. TUN needs `/dev/net/tun` and `CAP_NET_ADMIN`; `sbx ls` in TUN mode uses `ip` from `iproute2`.
- sing-box 1.12+ (optional alternative core; tested on 1.14):
  - macOS: `brew install sing-box`
  - Linux: your distro's package or the [official install guide](https://sing-box.sagernet.org/installation/package-manager/)
- Python 3.8+ (stdlib only), `bash`, `curl`, and `jq`
- For sing-box, the GeoIP rule set for your `--country` (default `ru`) at `/etc/sing-box/geoip-<code>.srs`. Not needed with `--country none`. Xray uses its own `geoip.dat`.

  ```sh
  sudo mkdir -p /etc/sing-box
  sudo curl -L -o /etc/sing-box/geoip-ru.srs https://raw.githubusercontent.com/SagerNet/sing-geoip/rule-set/geoip-ru.srs
  ```

  For another country, replace `ru` with its code in both places. `sb-gen` warns and prints this command if the file is missing.

## Install

Symlink the scripts into a directory on your `PATH` (here `~/.local/bin`), so edits in the repo take effect right away:

```sh
mkdir -p ~/.local/bin
ln -s "$PWD/sb-gen.py" ~/.local/bin/sb-gen
ln -s "$PWD/sbx"       ~/.local/bin/sbx
chmod +x sb-gen.py sbx
```

Make sure `~/.local/bin` is on your `PATH` (e.g. in `~/.zshrc` or `~/.bashrc`):

```sh
export PATH="$HOME/.local/bin:$PATH"
```

For agent-assisted setup, use the [sbx-setup skill](.agents/skills/sbx-setup/SKILL.md) (`/skill:sbx-setup` in Pi).

## Usage

### 1. Start or stop a core with `sbx`

```sh
sbx start 'https://SUBSCRIPTION/plain/config/'   # Xray-core, system-wide TUN mode
sbx stop                                       # stop Xray-core and remove its TUN routes
sbx start ./servers.txt --core sing-box         # sing-box, system-wide TUN mode
sbx stop --core sing-box
```

The subscription can be a URL or a local file, plain or base64-encoded, one share link per line. Unsupported links are reported and skipped. `sbx start` also accepts `--country`, `--include`, and `--exclude` as described below.

**TUN is the default for both cores.** It routes system TCP/UDP traffic without per-app proxy settings, subject to LAN and `--country` bypass rules. Stop any other VPN or proxy core first (for example, `sbx stop --core sing-box` before switching to Xray). Check the system exit IP without using any app proxy:

```sh
curl --noproxy '*' https://ipinfo.io/ip
```

Xray TUN leaves the OS DNS settings unchanged; LAN DNS can still go directly to the configured resolver. It uses direct DNS-over-HTTPS to resolve proxy server hostnames before they can carry traffic. TUN is not a kill switch.

For local-only Xray, use `sbx start <subscription> --mode proxy`, then point apps at SOCKS5 `127.0.0.1:2080` or HTTP `127.0.0.1:2081`. Test that mode with `curl --noproxy '' --proxy socks5h://127.0.0.1:2080 https://ipinfo.io/ip`.

Port `9091` is Xray's gRPC management API (`sbx now --core xray`), not a browser page or traffic proxy. Port `9090` belongs to sing-box's Clash API. A successful `sbx ls` test checks a candidate server, not whether an app is using the tunnel.

`sbx start` validates before using `sudo` to replace the selected service's config and restart it. Linux uses systemd (`xray.service` with `/usr/local/etc/xray/config.json`, or `sing-box.service` with `/etc/sing-box/config.json`). macOS uses the root Homebrew service and `$(brew --prefix)/etc/<core>/config.json`.

`sbx stop` leaves the config intact. On macOS, `start` registers and `stop` unregisters the service at boot; on Linux, neither changes boot enablement.

### 2. Generate and run manually (optional)

```sh
sb-gen 'https://SUBSCRIPTION/plain/config/' > config.json  # sing-box by default
sb-gen --core xray ./servers.txt > xray.json
xray run -test -config xray.json
sudo xray run -config xray.json  # TUN mode
```

`--mode tun` is the generator default for both cores. To generate a config that runs without TUN privileges, use `--mode proxy`. In manually run sing-box proxy mode, `--no-system-proxy` leaves desktop proxy settings unchanged.

Filtering (case-insensitive regex, matched against `"<tag> <server>"`, e.g. `vless | PL / VLESS (WS+TLS) #2 pl-globalcdn1.example.org`):

```sh
sb-gen --include 'cdn|PL /' --exclude 'hysteria2' 'https://SUBSCRIPTION/...' > config.json
```

`--exclude` is applied after `--include`.

Direct routing (local sites bypass the proxy):

- `--country ru` (default): `.ru` / `.рф` domains and Russian IPs go direct.
- `--country de`: any two-letter code. That country's TLD and GeoIP go direct. Extra TLDs are included for a few countries (`by`, `ua`, `kz`, `rs` IDN domains; `.uk` for `gb`).
- `--country none`: everything except private IPs goes through the proxy.

Xray applies GeoIP rules to IP destinations. For hostnames, it matches the domain suffix without resolving the hostname locally just to check GeoIP.

Sing-box options:

- `--cache PATH`: cache file location. Defaults to `/etc/sing-box/cache.db` for `tun` and `~/.cache/sing-box/cache.db` for `proxy`.

Validate and run the generated sing-box config:

```sh
sing-box check -c config.json

# TUN mode
sudo sing-box run -c config.json

# proxy mode
sing-box run -c config.json
```

### 3. Manage servers with `sbx`

Every `sbx` command accepts `--core xray|sing-box` before or after the command name. The flag overrides `SBX_CORE` for that invocation; if neither is set, `sbx` uses Xray. If you started Xray with an older `sbx`, rerun `sbx start <subscription>` once to enable its local management API on port `9091`.

```sh
sbx ls           # test all servers in parallel, sorted by latency
sbx ls --retries 2  # retry failed servers up to two more times
sbx ls --protocol hysteria  # test only Hysteria/Hysteria2 servers
sbx ls --country PL --protocol hysteria2  # test only Polish-labeled Hysteria2 servers
sbx use <name>   # switch server: exact name first, then substring match
sbx use auto     # switch to automatic selection and show the server it picked
sbx now          # show the current server (and what "auto" picked)

sbx now --core sing-box
sbx ls --core sing-box --protocol hysteria
sbx use auto --core sing-box
```

`sbx now` shows the manual selection or the server `auto` would pick for new proxied connections. For Xray, `auto` uses the first server as a fallback until it has a healthy probe result. A manual Xray selection is kept until you switch back to `auto` or restart the service.

`sbx ls` writes progress to stderr and the sorted table to stdout, so `sbx ls 2>/dev/null | head` gives just the top results. By default, each server is tested once; `--retries N` adds up to N passes over servers that still fail. Xray tests use a temporary localhost instance and do not change the running selection. Xray commands that need to read the installed config may ask for `sudo`.

`--country CC` matches a two-letter code or its flag emoji in the server label (e.g. `PL / Warsaw` or `🇵🇱 Warsaw`); it does not look up the server IP's location. `--protocol NAME` matches the core's protocol type or the protocol prefix added by `sb-gen`. Both filters are case-insensitive, and when combined a server must match both. `hy2` is an alias for `hysteria2`.

`sbx` and `sb-gen` label their progress and color terminal output automatically. Use `SBX_COLOR=always` to keep colors in captured logs (for example, `SBX_COLOR=always sbx ls 2>&1 | tee sbx.log`). Use `SBX_COLOR=never` or `NO_COLOR=1` to disable colors. Generated config JSON is always plain.

Environment variables:

| Variable           | Default                 | Meaning                                    |
| ------------------ | ----------------------- | ------------------------------------------ |
| `SBX_CORE`         | `xray`                  | default core; set `sing-box` for Clash API management |
| `SBX_XRAY_API`     | `127.0.0.1:9091`         | Xray gRPC API address                      |
| `SBX_API`          | `http://127.0.0.1:9090` | sing-box Clash API address                 |
| `JOBS`             | `16`                    | servers tested in parallel                 |
| `DELAY_TIMEOUT_MS` | `15000`                 | per-server test timeout                    |
| `CURL_MAX`         | timeout + 2s            | seconds curl waits for one test            |

```sh
JOBS=32 DELAY_TIMEOUT_MS=5000 sbx ls --retries 2
```

## What the generated sing-box config does

- Selector `proxy` (default `auto`) over all servers. `auto` is a `urltest` group that rechecks every 3 minutes against `gstatic.com/generate_204` with 100 ms tolerance.
- Direct routing for private IPs and the `--country` domains and GeoIP (by default `.ru` / `.рф` and RU IPs). Everything else goes through `proxy`.
- DNS over HTTPS to `1.1.1.1` through the proxy, local DNS for the `--country` domains. IPv4 only.
- Clash API on `127.0.0.1:9090` (used by `sbx`), with the selected server persisted in the cache file.
