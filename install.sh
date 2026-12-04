#!/usr/bin/env bash
# Installs the external tools reconwatch drives. Only missing tools are touched.
#
#   ./install.sh          Go tools and aquatone into your home directory (no sudo)
#   ./install.sh --apt    also install the packaged tools with sudo apt
#
# Run `python3 -m reconwatch --doctor` afterwards to see the result.
set -uo pipefail

APT=0
[[ "${1:-}" == "--apt" ]] && APT=1
BIN="$HOME/.local/bin"
mkdir -p "$BIN"
export PATH="$PATH:$HOME/go/bin:$BIN"

have() { command -v "$1" >/dev/null 2>&1; }

# tool name -> apt package (Kali / Debian)
declare -A APT_PKG=(
  [amass]=amass [subfinder]=subfinder [dnsx]=dnsx [httpx-toolkit]=httpx-toolkit [nmap]=nmap
  [ffuf]=ffuf [whatweb]=whatweb [katana]=katana [nuclei]=nuclei [whois]=whois [massdns]=massdns
  [dnsgen]=dnsgen [httprobe]=httprobe [chromium]=chromium [unzip]=unzip
)
# tool name -> go module
declare -A GO_PKG=(
  [assetfinder]=github.com/tomnomnom/assetfinder@latest
  [waybackurls]=github.com/tomnomnom/waybackurls@latest
  [gau]=github.com/lc/gau/v2/cmd/gau@latest
)

missing_apt=()
for tool in "${!APT_PKG[@]}"; do
  have "$tool" || missing_apt+=("${APT_PKG[$tool]}")
done
if ((${#missing_apt[@]})); then
  if ((APT)); then
    sudo apt update && sudo apt install -y "${missing_apt[@]}"
  else
    echo "Missing packaged tools. Install them with:"
    echo "  sudo apt install ${missing_apt[*]}"
    echo "or re-run:  ./install.sh --apt"
  fi
fi

for tool in "${!GO_PKG[@]}"; do
  have "$tool" && continue
  if have go; then
    echo "go install ${GO_PKG[$tool]}"
    go install "${GO_PKG[$tool]}" || echo "  failed to install $tool"
  else
    echo "$tool is missing and Go is not installed (sudo apt install golang-go)"
  fi
done

# aquatone is no longer packaged; use the last release binary (v1.7.0, 2019).
if ! have aquatone; then
  case "$(uname -m)" in
    x86_64) arch=amd64 ;;
    aarch64 | arm64) arch=arm64 ;;
    *) arch="" ;;
  esac
  if [[ -z "$arch" ]] || ! have unzip || ! have curl; then
    echo "aquatone: needs curl and unzip on amd64/arm64; skipped"
  else
    tmp="$(mktemp -d)"
    url="https://github.com/michenriksen/aquatone/releases/download/v1.7.0/aquatone_linux_${arch}_1.7.0.zip"
    echo "downloading aquatone from $url"
    if curl -fsSL -o "$tmp/aquatone.zip" "$url" && unzip -q -o "$tmp/aquatone.zip" aquatone -d "$tmp"; then
      install -m 755 "$tmp/aquatone" "$BIN/aquatone" && echo "  installed $BIN/aquatone"
    else
      echo "  failed to download aquatone"
    fi
    rm -rf "$tmp"
  fi
fi

echo
echo "Done. Check with:  python3 -m reconwatch --doctor"
