---
name: sbx-setup
description: Set up sbx on macOS or Linux. Use when asked to install sbx or sbx-tools, configure Xray-core or sing-box from a subscription, start a system-wide TUN proxy, verify the exit IP, or diagnose an sbx setup that does not route traffic.
---

# Set up sbx

Read the checkout's [README](../../../README.md) before running commands. Use the existing checkout if available; otherwise ask where to install it (`https://github.com/vahn-gh/sbx-tools.git`). Keep `sbx`, `sb-gen.py`, and their sibling Python modules together. Do not copy just the executable.

## Confirm the setup

- Identify the OS and check which tools and core are already installed. Use **Xray in TUN mode** unless the user requests sing-box or a local-only proxy. Xray TUN requires **26.11.9 or newer**; sing-box requires **1.12 or newer**. Do not silently downgrade to proxy mode or switch cores.
- Ask for a subscription URL or the path to a private local subscription file if one has not been supplied. `servers.txt` in examples is not a bundled file. Do not print subscription URLs, share links, or generated configs; they may contain credentials. Prefer a private local file when available.
- Check for an existing VPN (including Amnezia) or an existing core before starting TUN. Tell the user that starting the service changes routes and replaces its installed config. Confirm before disrupting an active VPN, replacing a hand-maintained config, or making privileged changes; give the exact command that needs approval.

## Install and start

1. Check for Bash, Python 3.8+, curl, and jq. On macOS, use `brew install xray` or `brew install sing-box` for the selected core. On Linux, follow the README's package or official installer instructions for the selected core. Xray TUN needs `/dev/net/tun` and `CAP_NET_ADMIN` in `xray.service`; its latency tests need `ip` from `iproute2`. Do not run downloaded installer scripts blindly or switch to root just to work around missing capabilities.
2. From the repository root, symlink the commands without overwriting existing entries. If a link already exists, inspect it and reuse it only if it points to the intended checkout.

   ```sh
   mkdir -p "$HOME/.local/bin"
   ln -s "$PWD/sbx" "$HOME/.local/bin/sbx"
   ln -s "$PWD/sb-gen.py" "$HOME/.local/bin/sb-gen"
   export PATH="$HOME/.local/bin:$PATH"
   command -v sbx
   ```

   Use `./sbx` instead if the user does not want shell or PATH changes. Only persist a PATH change if requested.
3. Stop the previous *managed* core with `sbx stop --core sing-box` or `sbx stop --core xray` after approval. Let the user disconnect third-party VPNs rather than killing their processes. Both cores use port `2080`; running them together also makes TUN verification unreliable.
4. Substitute the supplied subscription for the example path. Use `--country none` only if the user does not want country-based bypass or agrees to omit it; the default is `ru`. Sing-box needs the matching `.srs` file for country bypass. Xray uses `geoip.dat`.

   ```sh
   sbx start '/path/to/private-subscription.txt' --core xray --mode tun
   sbx now --core xray
   ```

   For sing-box, pass `--core sing-box` to both commands. For local-only service, use `--mode proxy`. `sbx start` validates and installs the config, then restarts the core through Homebrew Services on macOS or systemd on Linux. On macOS, it also registers the root service to start at boot.

## Verify and troubleshoot

- For TUN, after asking before any external connectivity check, run `curl --noproxy '*' --max-time 10 https://ipinfo.io/ip` to test the system route without an app-level proxy. Check against an agreed baseline or expected exit, and report whether it changed rather than copying the IP into shared logs. `sbx now` shows the selected server, not proof of system routing.
- For Xray `--mode proxy`, use `curl --noproxy '' --proxy socks5h://127.0.0.1:2080 --max-time 10 https://ipinfo.io/ip`. HTTP proxy is `127.0.0.1:2081`. Plain curl and unconfigured apps are not routed in proxy mode.
- `9091` is Xray's gRPC control port; `9090` is sing-box's Clash API. Do not test either by opening it as a proxy or web page. Use `sbx now --core xray` or `sbx now --core sing-box`. For candidate tests, use `sbx ls --core xray --protocol hysteria --retries 1` or the matching core with other filters. A successful latency test does not verify TUN egress.
- If the service fails, check the selected manager (`brew services` with the matching privilege level, or `systemctl status <core>.service` and `journalctl -u <core>.service`), the core version, and port conflicts before reinstalling anything. Check that the generated config has a TUN inbound if plain curl still bypasses Xray; do not dump the full config. Xray does not rewrite OS DNS settings and TUN is not a kill switch.
- To roll back, run `sbx stop --core <selected-core>` with approval. It leaves the config intact; on macOS it also unregisters startup at boot. Restore a previously running VPN or service only with the user's approval. Report what was installed, which core and mode were selected, and whether live egress was actually verified.
