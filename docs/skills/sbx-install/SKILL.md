---
name: sbx-install
description: Help a user install, configure, verify, or stop sbx on macOS or systemd Linux. Use for first-time Xray or sing-box setup from an existing proxy subscription or server-link file, and for choosing between local proxy and system-wide TUN modes.
compatibility: Works with any agent that can read the sbx-tools README. Running setup requires a terminal on the target macOS or systemd Linux machine; package installation and service changes may require interactive administrator authorization.
---

# Set up sbx

Use `README.md` in the user's `sbx-tools` checkout as the source for install commands, supported versions, service paths, and troubleshooting. If this skill was installed separately, locate the checkout by finding `sbx` and `sb-gen.py` together, or ask for its location. If there is no checkout, use the [project README](https://github.com/vahn-gh/sbx-tools#readme). Run commands from the checkout. If you have no terminal on the target machine, give the user the commands to run there instead of running them in your own environment.

## 1. Check and choose

- Identify the target OS (`uname -s`), whether Homebrew or systemd is available, and whether the chosen core is installed. Use **Xray** unless the user requests **sing-box**. Confirm the installed version and use the README's platform-specific requirements. Xray TUN requires 26.11.9 or newer; use proxy mode or upgrade if it is older.
- Ask whether the user wants only selected apps proxied or system-wide routing. Recommend **proxy mode** for a first test. Explain that **TUN** changes system routing, is not a kill switch, and may leave system DNS unchanged. Use `--country none` unless the user asks for country-specific bypass. This flag controls which traffic goes direct, not which server gets picked.
- Ask about any active VPN, proxy app, or existing service that might conflict. Don't stop one without confirmation, especially on a remote session. Before installing packages or touching a live service, explain what will change and get the user's go-ahead. For `start`, name the config path from the README and explain that both modes replace it and restart the service. Back up any existing config privately before proceeding; note the original service state and the backup path for recovery.

## 2. Start without exposing credentials

Never ask the user to paste a subscription URL or server links into chat. Do not read, print, or log subscription files or generated configs. If the user supplies a path to a private, user-readable file outside the checkout, pass only that path as the first argument to `start`. If the only input is a URL, have the user run the command in their own terminal and warn that shell history can retain it. Use a placeholder in messages and examples.

For Xray local proxy mode:

```sh
./sbx start '/path/to/private-subscription-file' --core xray --mode proxy --country none
```

For system-wide routing, change `--mode proxy` to `--mode tun`. For sing-box, use `--core sing-box` consistently on `start`, `now`, and `stop`. Use the README's dependency and service instructions for the chosen core. Run `sbx` as the normal user. If a password prompt needs a real terminal, hand the command to the user; never request their password or suggest changing sudo policy.

## 3. Verify and hand off

- Run `./sbx now --core xray` (or `--core sing-box`) to check selection. A selection does not prove that traffic is going through the proxy.
- For proxy mode, confirm traffic using the README's explicit SOCKS5 test. Tell the user which local host and port to configure in their app. For TUN mode, use the direct public-IP check in the README and compare with the disconnected baseline if available. Explain that these tests contact an external IP-checking service; let the user run them if they don't want the agent making that request.
- Report the mode, selected core, what was verified, and anything still unverified. If a step fails, report the sanitized error and don't switch modes or restart other services on your own.
- Give the matching `./sbx stop --core xray` or `./sbx stop --core sing-box` command. `stop` does not restore the old config. If the user needs to roll back, have them clear any per-app proxy settings, restore their backup, and return the original service to its prior running and startup state.
