#!/usr/bin/env bash
# Preview a home-directory backup. Pass --apply to copy the files.
set -euo pipefail

usage() {
    echo "Usage: bash backup_home.sh [--apply] [--delete] [--] DESTINATION" >&2
    exit 2
}

apply=false
mirror=false
while (( $# )); do
    case "$1" in
        --apply) apply=true ;;
        --delete) mirror=true ;;
        --) shift; break ;;
        -*) usage ;;
        *) break ;;
    esac
    shift
done
[[ $# == 1 && -n $1 ]] || usage
destination=$1
args=(--archive --human-readable --itemize-changes --exclude='/backup_home.log' --exclude='.cache/' --exclude='Downloads/')
if [[ $destination != /* && $destination == *:* && ${destination%%:*} != */* ]]; then
    # Require an explicit remote directory for single-colon SSH targets.
    remote_path=${destination#*:}
    [[ $remote_path != :* && -n $remote_path && $remote_path != / && $remote_path != . ]] || usage
else
    source_dir=$(realpath -- "$HOME")
    target_dir=$(realpath -m -- "$destination")
    if [[ $target_dir == / || $target_dir == "$source_dir" || $target_dir == "$source_dir/"* || $source_dir == "$target_dir/"* ]]; then
        echo "Choose a separate backup directory outside the source tree." >&2
        exit 2
    fi
fi
if "$mirror"; then
    args+=(--delete)
    echo "Mirror mode includes deletion of destination-only files."
fi
if ! "$apply"; then
    args+=(--dry-run)
    echo "Preview only. Review the listed changes before rerunning with --apply."
fi

log_file="$HOME/backup_home.log"
rsync "${args[@]}" -- "$HOME/" "$destination" 2>&1 | tee -a "$log_file"
if "$apply"; then
    echo "[$(date)] Backup completed successfully." | tee -a "$log_file"
else
    echo "Preview completed."
fi
