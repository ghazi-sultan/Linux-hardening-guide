#!/usr/bin/env bash
# Configure UFW on Ubuntu/Debian. Supply every SSH port you intend to keep.
set -euo pipefail
ports=("$@")
if [[ -n ${SSH_CONNECTION:-} ]]; then
    read -r _ _ _ connected_port <<< "$SSH_CONNECTION"
    ports+=("$connected_port")
fi
if (( ${#ports[@]} == 0 )); then
    echo "Supply the listening SSH port(s), e.g. bash firewall_setup.sh 22. Check sudo ss -ltnp first." >&2
    exit 2
fi
for port in "${ports[@]}"; do
    if [[ ! $port =~ ^[1-9][0-9]{0,4}$ ]] || (( port > 65535 )); then
        echo "Invalid SSH port: $port" >&2
        exit 2
    fi
done

if ! command -v ufw >/dev/null; then
    sudo apt-get update
    sudo apt-get install -y ufw
fi
for port in "${ports[@]}"; do
    sudo ufw allow "$port/tcp"
done
sudo ufw default deny incoming
sudo ufw default allow outgoing
# Leave UFW's own remote-access confirmation enabled.
sudo ufw enable
sudo ufw status verbose
