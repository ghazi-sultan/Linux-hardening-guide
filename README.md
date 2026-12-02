# Linux Hardening Guide with Bash Scripts

## 1. Introduction
- Why hardening is important for Linux systems (servers, desktops, IoT).
- Scope: beginner-friendly but covers essential security practices.
- Includes Bash scripts to automate common tasks.

---

## 2. Keep Your System Updated
- Update package lists & install available updates.
- Enable automatic security updates.

    sudo apt update && sudo apt upgrade -y   # Debian/Ubuntu
    sudo dnf update -y                       # Fedora/RHEL

- **Script:** `update_system.sh` – automates system update and cleanup.

---

## 3. Manage Users and Permissions
- Enforce strong password policies (`/etc/login.defs`).
- Remove unnecessary users & groups.
- Add users to `sudo` group instead of using root login.

    sudo usermod -aG sudo <username>

- Use [check_users.sh](scripts/check_users.sh) to see active sessions. Use the account checks in [linux_audit.sh](scripts/linux_audit.sh) to identify UID 0 accounts and accounts with an empty password field.

---

## 4. Secure SSH Access
These steps target a key-only Ubuntu/Debian host running `ssh.service`. They disable password and keyboard-interactive login. Hosts that use PAM prompts for MFA need their own policy. If the host does not need an SSH server, skip these steps.

1. Keep your current admin session open and have console access for recovery. Identify the server's actual listening port using `sudo ss -ltnp`. In an SSH session the last field of `echo "$SSH_CONNECTION"` is its server-side port.
2. From a second terminal, sign in as a **non-root** admin using the command below. Replace the port, account and host. Run `sudo -v` after connecting. Disabling connection sharing ensures this is a fresh authentication.
   ```bash
   ssh -o ControlPath=none -o PreferredAuthentications=publickey -o BatchMode=yes -p 2222 admin@example-host
   ```
3. Run `sudo bash scripts/secure_ssh.sh`. It saves the previous guide-owned snippet, validates syntax with `sshd -t`, checks global settings with `sshd -T`, and reloads SSH. Repeat the fresh login and sudo test before typing `VERIFIED`. Entering anything else or pressing Ctrl+C at the prompt restores the prior settings. Save the rollback commands printed before the change in case you need the console.
4. If you use `Match` rules, inspect the policy for each relevant connection using `sudo sshd -T -C user=admin,host=client.example,addr=192.0.2.10` with your actual connection details. Global settings alone cannot confirm per-user exceptions.

## 5. Configure Firewall

- On Ubuntu/Debian, [firewall_setup.sh](scripts/firewall_setup.sh) allows the supplied SSH port(s) before enabling UFW. It also allows the current session's server port when `SSH_CONNECTION` is available. Supply the port explicitly when running from a console or through sudo.
- For a host **already listening on 2222**, run `bash scripts/firewall_setup.sh 2222`. Substitute your actual port. Add any other required inbound service rules before enabling UFW.
- Keep the original SSH session open. Check `sudo ufw status verbose` and repeat the fresh login from step 2. If the firewall blocks it, allow the correct port from the open session or console and retest. If you changed ports, keep the old SSH rule until the new connection succeeds.

---

## 6. Disable Unnecessary Services
- Check enabled services:

    systemctl list-unit-files --type=service --state=enabled

- Disable unused services.
- **Script:** `disable_services.sh` – interactively disable services.

---

## 7. File System Security
- Set restrictive `/tmp` mount options (e.g., `noexec`, `nodev`, `nosuid`).
- Enable full-disk encryption with LUKS (new installs).
- Install and configure `AIDE` for integrity checks.

    sudo apt install -y aide
    sudo aideinit

- **Script:** `audit_filesystem.sh` – checks for insecure file permissions.

---

## 8. Log Monitoring
- Use `journalctl` and `/var/log/*` for system/app logs.
- Configure log rotation (e.g., `logrotate`).
- Consider remote/centralized logging.
- Run `sudo bash scripts/log_report.sh` to summarize the previous 24 hours. It reads the system journal, falling back to Ubuntu/Debian text logs and recent numbered rotations (plain or gzip; Python 3.7+ required for this fallback). SSH successes include password and public-key logins.
- Sanitized example: `Dec  2 10:04:51 lab-host sshd[1234]: Accepted publickey for analyst from 192.0.2.10 port 51000 ssh2: ED25519 SHA256:REDACTED`.
- Each section identifies its source. Zero matches is a result for the available records. An unreadable source marks coverage unknown and causes a nonzero exit. Inspect the private report under `/var/log/security_reports/`.

---

## 9. Intrusion Detection
- Install `rkhunter` and/or `chkrootkit`.
- Schedule regular scans and review results.
- **Script:** `run_rkhunter.sh` – runs a rootkit check and (optionally) emails results.

---

## 10. AppArmor or SELinux
- Verify status of SELinux or AppArmor.

    sestatus        # SELinux (RHEL/Fedora)
    sudo aa-status  # AppArmor (Ubuntu/Debian)

- Enforce targeted policy; avoid disabling unless necessary.

---

## 11. Backup & Recovery
- Use `rsync` for local/remote backups.
- Schedule backups with `cron` or `systemd` timers.
- Test restoration regularly.
- Run [backup_home.sh](scripts/backup_home.sh) as the user whose home directory you want to copy. Use a dedicated destination outside the source tree. A local directory or an SSH destination such as `user@host:/backups/analyst/` works.
- `bash scripts/backup_home.sh /mnt/backup/analyst/` previews the copy. Review the itemized output, then add `--apply` to copy. Scheduled jobs must also pass `--apply`. Destination-only files are preserved by default.
- For an exact mirror of included files, preview with `--delete` first. Inspect all deletion entries before rerunning with `--apply --delete`. A mirror propagates accidental source deletions, so keep separate backup generations if you need recovery history.
- **Restore drill (local example).** With the backup drive mounted, set `dest` to its dedicated directory. Create a unique test file, back it up, restore it to a temporary directory and compare hashes. Use a source outside the excluded Downloads and cache directories.

  ```bash
  dest=/mnt/backup/analyst
  sample=$(mktemp "$HOME/restore-test.XXXXXXXX")
  printf 'Recovery check\n' > "$sample"
  bash scripts/backup_home.sh "$dest/" &&
    bash scripts/backup_home.sh --apply "$dest/" &&
    restored=$(mktemp -d) &&
    cp -- "$dest/${sample##*/}" "$restored/" &&
    sha256sum -- "$sample" "$restored/${sample##*/}" &&
    cmp -- "$sample" "$restored/${sample##*/}" && echo "Restore verified"
  ```

---

## 12. Quick Security Audit Script
- One script to run multiple checks:
  - Firewall status
  - SSH configuration sanity checks
  - Package update status
  - Weak/default accounts & sudoers sanity
- **Script:** `linux_audit.sh`

---

## Bash Scripts in This Guide
1. `update_system.sh` – Automates system update and cleanup.
2. [check_users.sh](scripts/check_users.sh) – Lists active user sessions with `who` and `w`.
3. `secure_ssh.sh` – Applies secure SSH configuration.
4. `firewall_setup.sh` – Configures recommended firewall rules.
5. `disable_services.sh` – Interactively disables unnecessary services.
6. `audit_filesystem.sh` – Checks for insecure file permissions.
7. `log_report.sh` – Generates a daily log summary.
8. `run_rkhunter.sh` – Runs a rootkit scan and emails results.
9. [backup_home.sh](scripts/backup_home.sh) – Previews a home directory backup and copies files with `--apply`.
10. [linux_audit.sh](scripts/linux_audit.sh) – Checks firewall and SSH settings, available updates, UID 0 accounts, empty password fields, and sudo access.
