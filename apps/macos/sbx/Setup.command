#!/bin/bash
# Only Terminal.app runs setup. Routine operations never enter interactive setup.
set -euo pipefail
export PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
unset SBX_XRAY_API
support="$HOME/Library/Application Support/sbx"
marker="$support/setup-complete"
cli_dir="$(/usr/bin/dirname "$0")/CLI"
cli="$cli_dir/sbx"
status_script="$cli_dir/xray_status.py"

if [[ ! -x "$cli" || ! -r "$status_script" ]]; then
    echo 'Bundled sbx is missing. Reinstall the app.' >&2
    exit 1
fi

check_tools() {
    missing=()
    # Apple's Python launcher can prompt for developer tools even during a status check.
    case "$(command -v python3)" in
        '') missing+=(python) ;;
        /usr/bin/python3) xcode-select -p >/dev/null 2>&1 || missing+=(python) ;;
    esac
    command -v jq >/dev/null || missing+=(jq)
    [[ -x "$prefix/opt/xray/bin/xray" ]] || missing+=(xray)
}

confirm() {
    local answer
    read -r -p "$1 [y/N] " answer
    case "$answer" in
        y|Y|yes|YES) ;;
        *) echo 'Canceled.'; exit 1 ;;
    esac
}

install_homebrew() {
    local installer checksum
    confirm 'Homebrew is required to manage Xray. Run the official Homebrew installer?'
    installer=$(curl -q -fsSL https://raw.githubusercontent.com/Homebrew/install/d76ed6a2cee071ed104b97d56dd728fb42db1aef/install.sh)
    checksum=$(printf '%s\n' "$installer" | shasum -a 256)
    [[ ${checksum%% *} == 1a3e980f037257256f665a6dd3a67091d6f760e62459ea73c1bbd2e454c6530b ]] || {
        echo 'Homebrew installer checksum did not match.'
        exit 1
    }
    /bin/bash -c "$installer"
}

read_config() {
    if [[ -r "$config" ]]; then
        cat "$config"
    else
        sudo /bin/cat "$config"
    fi
}

configure_xray() {
    local mode country source backup
    echo 'tun routes system traffic through Xray. proxy only serves apps configured for it.'
    read -r -p 'Mode (tun/proxy): ' mode
    [[ $mode == tun || $mode == proxy ]] || { echo 'Choose tun or proxy.'; exit 1; }
    read -r -p 'Country to bypass (two-letter code or none): ' country
    [[ $country == none || $country =~ ^[a-zA-Z]{2}$ ]] || { echo 'Invalid country.'; exit 1; }
    IFS= read -rs -p 'Subscription URL or absolute file path (hidden): ' source
    echo
    [[ $source == https://* || $source == http://* || ( $source == /* && -f $source && -r $source ) ]] || {
        echo 'Enter a subscription URL or a readable file path.'
        exit 1
    }

    echo "sbx start will replace $config (backing up any existing file), restart Xray and enable it at boot."
    echo 'Disconnect other VPNs first. Terminal may ask for your administrator password.'
    confirm "Start Xray in $mode mode with country bypass: $country?"
    if [[ -f "$config" ]]; then
        backup=$(mktemp "$support/xray-backup.XXXXXXXX")
        read_config > "$backup"
        echo "Private config backup: $backup"
    fi

    # sb-gen accepts a file containing a URL. Keep the subscription out of argv and shell history.
    if [[ $source == /* ]]; then
        cat "$source"
    else
        printf '%s\n' "$source"
    fi | "$cli" start /dev/stdin --core xray --mode "$mode" --country "$country"
}

if (( $# )); then
    [[ $EUID != 0 && -f "$marker" ]] || exit 10
    brew=$(command -v brew) || exit 10
    prefix=${brew%/bin/brew}
    check_tools
    [[ ${#missing[@]} == 0 && -f "$prefix/etc/xray/config.json" ]] || exit 10
    case "$1" in
        --check) exit 0 ;;
        --status) exec "$cli" status --json --core xray ;;
        --select) exec "$cli" use --core xray "--config-id=$2" "--exact=$3" ;;
        --start|--stop|--tun-on|--tun-off)
            exec python3 -B "$cli_dir/xray_macos.py" "$1" "$prefix/etc/xray/config.json" "${2:-}"
            ;;
        --probe)
            export PATH="$prefix/opt/xray/bin:$PATH"
            exec "$cli" ls --core xray --jsonl "--app-config-id=$2"
            ;;
        *) exit 1 ;;
    esac
fi

trap 'if [[ $? != 0 ]]; then echo "Setup incomplete. Reopen sbx and click Set Up to retry."; fi' EXIT
trap 'exit 130' INT
printf 'sbx setup — press Control-C to cancel.\n'
command -v brew >/dev/null || install_homebrew
prefix=$(brew --prefix)
export PATH="$prefix/opt/xray/bin:$PATH"
check_tools
if (( ${#missing[@]} )); then
    confirm "Missing tools: ${missing[*]}. Run brew install ${missing[*]}?"
    brew install "${missing[@]}"
    check_tools
    if (( ${#missing[@]} )); then
        echo "Still unavailable after installation: ${missing[*]}"
        exit 1
    fi
fi

mkdir -p "$support"
config="$prefix/etc/xray/config.json"
if [[ -f "$marker" && -f "$config" ]] &&
    [[ -f /Library/LaunchDaemons/sh.brew.xray.plist || -f /Library/LaunchDaemons/homebrew.mxcl.xray.plist ]]; then
    confirm 'Read the Xray config and refresh the private tunnel list? This may require administrator permission.'
    read_config | python3 -B "$status_script" --index "$config"
    echo 'Tunnel list refreshed. Reopen sbx from the menu bar.'
    exit 0
fi

managed=false
if [[ -f "$config" ]]; then
    echo "Checking $config for an existing sbx configuration."
    if [[ ! -r "$config" ]]; then
        confirm 'Use administrator permission to read the Xray config?'
        sudo -v
    fi
    managed=$(read_config | jq -r '.api.tag == "sbx-api" and any(.routing.balancers[]?; .tag == "auto")')
fi

if [[ $managed == true ]]; then
    echo 'Reusing the existing sbx configuration.'
    if ! "$cli" now --core xray >/dev/null 2>&1; then
        confirm 'Xray is not responding. Start the existing service and enable it at boot? This may change system routing.'
        sudo "$(command -v brew)" services start xray
    fi
else
    configure_xray
fi

# Homebrew can return before the local Xray API begins accepting requests.
for attempt in {1..10}; do
    if "$cli" now --core xray >/dev/null 2>&1; then
        read_config | python3 -B "$status_script" --index "$config"
        touch "$marker"
        echo 'Setup complete. Reopen sbx from the menu bar.'
        exit 0
    fi
    sleep 1
done
echo 'Could not verify the selected server. Check the Xray service. It may still be running.'
exit 1
