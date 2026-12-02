#!/usr/bin/env bash
# Ubuntu/Debian with OpenSSH, /etc/ssh/sshd_config.d and ssh.service.
set -euo pipefail
if (( EUID != 0 )); then
    echo "Run with sudo bash secure_ssh.sh." >&2
    exit 1
fi
command -v sshd >/dev/null || { echo "Install openssh-server first." >&2; exit 1; }
systemctl is-active --quiet ssh.service || { echo "Start ssh.service first." >&2; exit 1; }
exec 9>/run/lock/ssh-hardening-guide.lock
flock -n 9 || { echo "Another SSH hardening session is active." >&2; exit 1; }
sshd -t
echo "Keep" this session open. From another terminal, test a non-root admin's key-only login and sudo access."
read -r -p "Type KEY-TESTED after that login succeeds: " answer
[[ $answer == KEY-TESTED ]] || exit 1

snippet=/etc/ssh/sshd_config.d/00-hardening-guide.conf
if [[ ! -d /etc/ssh/sshd_config.d || -L $snippet || ( -e $snippet && ! -f $snippet ) ]]; then
    echo "Expected a regular configuration file in /etc/ssh/sshd_config.d." >&2
    exit 1
fi
backup=$(mktemp -d /root/ssh-hardening.XXXXXXXX)
if [[ -f $snippet ]]; then
    cp -p -- "$snippet" "$backup/previous.conf"
    echo "Rollback: sudo cp -p '$backup/previous.conf' '$snippet'"
else
    echo "Rollback: sudo rm -f '$snippet'"
fi
echo "Then run: sudo sshd -t && sudo systemctl reload ssh.service"
restore_on_exit() {
    status=$?
    trap - EXIT HUP INT TERM
    if [[ -f $backup/previous.conf ]]; then
        cp -p -- "$backup/previous.conf" "$snippet" || exit 1
    else
        rm -f -- "$snippet" || exit 1
    fi
    sshd -t && systemctl reload ssh.service || { echo "Recovery needs console attention." >&2; exit 1; }
    echo "Restored the previous SSH configuration." >&2
    exit "$status"
}
trap restore_on_exit EXIT
trap 'exit 1' HUP INT TERM
cat > "$backup/new.conf" <<'CONFIG'
PermitRootLogin no
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitEmptyPasswords no
CONFIG
install -m 0644 "$backup/new.conf" "$snippet"
sshd -t
effective=$(sshd -T)
for setting in 'permitrootlogin no' 'pubkeyauthentication yes' 'passwordauthentication no' 'kbdinteractiveauthentication no' 'permitemptypasswords no'; do
    if ! grep -Fxq "$setting" <<< "$effective"; then
        echo "Global setting did not take effect: $setting. Check Include order." >&2
        exit 1
    fi
done
systemctl reload ssh.service
echo "Open a NEW key-only login with connection sharing disabled. Check sudo access again."
read -r -p "Type VERIFIED to keep the change. Any other answer rolls it back: " answer
[[ $answer == VERIFIED ]] || exit 1
trap - EXIT HUP INT TERM
echo "SSH configuration retained. Recovery information: $backup"
