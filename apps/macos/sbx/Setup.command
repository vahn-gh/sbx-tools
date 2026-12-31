#!/bin/bash
# Terminal.app runs setup interactively. The panel only runs the read-only --check.
set -euo pipefail
export PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
unset SBX_XRAY_API
support="$HOME/Library/Application Support/sbx"
marker="$support/setup-complete"
revision=8f654b6fd5f3b7de5b3b1afeb1b6173e7f73968f
checkout="$support/cli-$revision"

find_cli() {
    local candidate dir
    for candidate in "$HOME/.local/bin/sbx" /opt/homebrew/bin/sbx /usr/local/bin/sbx "$checkout/sbx"; do
        [[ -x "$candidate" && -f "$candidate" ]] || continue
        dir=$(dirname "$(realpath "$candidate")")
        if [[ -r "$dir/sb-gen.py" && -r "$dir/sbx_output.py" && -r "$dir/xray_config.py" && -r "$dir/xray_probe.py" ]]; then
            cli=$candidate
            return 0
        fi
    done
    return 1
}

has_tool() {
    local path
    path=$(command -v "$1") || return 1
    # The system Python and Git launchers can prompt for developer tools.
    [[ $path != /usr/bin/* ]] || xcode-select -p >/dev/null 2>&1
}

check_tools() {
    missing=()
    has_tool python3 || missing+=(python)
    has_tool git || missing+=(git)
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

install_cli() {
    confirm "Install sbx and its Python files from github.com/vahn-gh/sbx-tools in $checkout?"
    if [[ -e "$checkout" && ! -d "$checkout/.git" ]]; then
        echo "Cannot install over an existing directory: $checkout"
        exit 1
    fi
    git init -q "$checkout"
    git -C "$checkout" fetch --depth=1 https://github.com/vahn-gh/sbx-tools.git "$revision"
    git -C "$checkout" checkout -q --detach "$revision"
    find_cli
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

if [[ ${1:-} == --check ]]; then
    [[ -f "$marker" ]] || exit 1
    brew=$(command -v brew)
    prefix=${brew%/bin/brew}
    check_tools
    [[ ${#missing[@]} == 0 && -f "$prefix/etc/xray/config.json" ]] || exit 1
    find_cli
    exit 0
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
find_cli || install_cli
config="$prefix/etc/xray/config.json"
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
        touch "$marker"
        echo 'Setup complete. Reopen sbx from the menu bar.'
        exit 0
    fi
    sleep 1
done
echo 'Could not verify the selected server. Check the Xray service. It may still be running.'
exit 1
