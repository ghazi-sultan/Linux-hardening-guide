#!/usr/bin/env bash
# Generate a daily security log summary on a Linux system.
set -euo pipefail
(( EUID == 0 )) || { echo "Run with sudo to read system authentication logs." >&2; exit 1; }
umask 077
report_dir=/var/log/security_reports
mkdir -p "$report_dir"
report=$(mktemp "$report_dir/security_log_summary_$(date +%F_%H-%M-%S)_XXXXXX")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
helper=$(dirname -- "$0")/recent_syslog.py
incomplete=0
auth_source=""
system_source=""

read_text_window() {
    LC_ALL=C python3 "$helper" "$1" > "$2"
}

# Probe the system journal for a readable record before choosing it as the source.
if command -v journalctl >/dev/null && last=$(journalctl --system -q -n 1 --no-pager) && [[ -n $last ]] &&
   journalctl --system -q --since "24 hours ago" --no-pager > "$work/system"; then
    auth_source="system journal"
    system_source="system journal"
    auth_file="$work/system"
else
    auth_file="$work/auth"
    if read_text_window /var/log/auth.log "$auth_file"; then auth_source="/var/log/auth.log and recent rotations"; fi
    if read_text_window /var/log/syslog "$work/system"; then system_source="/var/log/syslog and recent rotations"; fi
fi

section() {
    local title=$1 source=$2 file=$3 pattern=$4 rc
    printf '\n[%s]\n' "$title"
    if [[ -z $source ]]; then
        echo "Source unavailable or unreadable; coverage unknown."
        incomplete=1
        return
    fi
    echo "Source: $source"
    if grep -Ei -- "$pattern" "$file"; then
        return
    else
        rc=$?
    fi
    if (( rc == 1 )); then
        echo "No matching entries in the available last 24 hours."
    else
        echo "Read error; coverage unknown."
        incomplete=1
    fi
}

ssh_tag='sshd(-session|-auth)?(\[[0-9]+\])?:[[:space:]]+'
{
    echo "Daily security log summary | $(date) | Previous 24 hours"
    section "FAILED SSH LOGINS" "$auth_source" "$auth_file" "${ssh_tag}Failed (password|publickey) "
    section "SUCCESSFUL SSH LOGINS" "$auth_source" "$auth_file" "${ssh_tag}Accepted (password|publickey) "
    section "SUDO COMMANDS USED" "$auth_source" "$auth_file" 'sudo(\[[0-9]+\])?:.*COMMAND='
    if [[ $system_source == "system journal" ]]; then
        printf '\n[CRITICAL SYSTEM ERRORS]\n'
        if journalctl --system -q -p 0..2 --since "24 hours ago" --no-pager > "$work/critical"; then
            if [[ -s $work/critical ]]; then cat "$work/critical"; else echo "No matching entries in the available last 24 hours."; fi
        else
            echo "Read error; coverage unknown."
            incomplete=1
        fi
    else
        section "SYSTEM ERRORS (TEXT MATCH)" "$system_source" "$work/system" 'error'
    fi
    section "DISK SPACE WARNINGS" "$system_source" "$work/system" 'disk space|no space left on device'
} > "$report"
echo "Security log summary saved to: $report"
exit "$incomplete"
