#!/usr/bin/env bash
#
# sys_snapshot.sh - save a timestamped report of a Linux system's state.
# Read-only: it changes nothing except creating the report file.

usage() {
  cat <<EOF
Usage: $0 [output_directory]

Records users, processes, open ports, and scheduled jobs in a text report.

  output_directory   Where to save the report (default: current directory)
  -h, --help         Show this message

Run with sudo for more complete results.
EOF
}

# Print a heading so the report is easy to scan.
section() {
  echo
  echo "=== $1 ==="
}

# Run a command if it is installed; otherwise note that it was skipped.
run() {
  if command -v "$1" > /dev/null; then
    "$@" 2>&1
  else
    echo "[skipped: $1 is not installed]"
  fi
}

system_info() {
  section "SYSTEM"
  echo "Hostname: $(uname -n)"
  echo "Kernel:   $(uname -sr)"
  echo "Taken by: $(id -un)"
  run uptime
}

user_info() {
  section "LOGGED-IN USERS"
  run who

  section "ACCOUNTS WITH A LOGIN SHELL"
  # /etc/passwd fields are split by ':'  1=name  3=user ID  7=shell
  awk -F: '$7 !~ /(nologin|false|sync|shutdown|halt)$/ {print $1, "uid=" $3, $7}' /etc/passwd

  section "ACCOUNTS WITH ROOT POWERS (UID 0)"
  # Normally only root. Anything else deserves a closer look.
  awk -F: '$3 == 0 {print $1}' /etc/passwd
}

process_info() {
  section "ALL PROCESSES"
  run ps -eo user,pid,ppid,lstart,args
}

network_info() {
  section "LISTENING PORTS"
  run ss -tulpn
}

scheduled_jobs() {
  section "CRON JOBS FOR $(id -un)"
  run crontab -l

  section "SYSTEM CRON FILES"
  for file in /etc/crontab /etc/cron.d/*; do
    if [[ -f "$file" && -r "$file" ]]; then
      echo "--- $file"
      grep -vE '^[[:space:]]*(#|$)' "$file"   # hide comments and blank lines
    fi
  done

  section "SYSTEMD TIMERS"
  run systemctl list-timers --all --no-pager
}

# ---- The script starts here ----

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

outdir="${1:-.}"

if [[ ! -d "$outdir" || ! -w "$outdir" ]]; then
  echo "Error: $outdir is not a writable directory" >&2
  exit 1
fi

# Reports hold sensitive details, so make new files readable only by you.
umask 077

report="$outdir/snapshot_$(uname -n)_$(date +%Y-%m-%d_%H%M%S).txt"

{
  echo "System snapshot: $(date)"
  system_info
  user_info
  process_info
  network_info
  scheduled_jobs
} > "$report"

echo "Report saved to $report"

if (( EUID != 0 )); then
  echo "Note: not running as root, so some details may be missing." >&2
fi
