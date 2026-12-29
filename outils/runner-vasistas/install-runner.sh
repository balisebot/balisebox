#!/usr/bin/env bash
# Install the self-hosted GitHub Actions runner for Vasistas on
# tranoserver (Ubuntu). See docs/ci-self-hosted.md for the why and the
# security notes. Idempotent: safe to re-run, it keeps the registration.
#
#   sudo RUNNER_TOKEN=<registration token> bash scripts/ci/install-runner.sh
#
# The registration token comes from the repository page:
# Settings, Actions, Runners, New self-hosted runner. It expires after
# one hour and is used once, at configure time. It is never written to
# disk by this script. Without RUNNER_TOKEN the script installs
# everything and stops before registering, saying what is missing.
set -euo pipefail

REPO_URL="https://github.com/Walson-A/vasistas"
RUNNER_USER="vasistas-runner"
RUNNER_HOME="/opt/vasistas-runner"
RUNNER_NAME="tranoserver-vasistas"
LABELS="vasistas,tranoserver"

if [ "$(id -u)" -ne 0 ]; then
  echo "Run me with sudo: sudo RUNNER_TOKEN=... bash $0" >&2
  exit 1
fi

# The emulator needs hardware acceleration. Fail early, with the fix,
# rather than discovering it in a red CI run.
if [ ! -e /dev/kvm ]; then
  echo "No /dev/kvm on this machine: enable virtualisation in the firmware," >&2
  echo "or the Android emulator job will crawl. Aborting." >&2
  exit 1
fi

echo "== Packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
# Build tools for the Rust workspace, the shared libraries the Android
# emulator links against, and the small tools the workflow shells out to.
apt-get install -y -qq --no-install-recommends \
  build-essential pkg-config curl jq git unzip xz-utils python3 \
  libx11-6 libx11-xcb1 libxcb1 libpulse0 libgl1 libegl1 libnss3 \
  libxcomposite1 libxcursor1 libxdamage1 libxi6 libxtst6 libxrandr2 \
  libxkbfile1 libasound2t64 libdbus-1-3 libxkbcommon0 libxkbcommon-x11-0 \
  libxcb-cursor0 libfontconfig1 libfreetype6 \
  || apt-get install -y -qq --no-install-recommends \
  build-essential pkg-config curl jq git unzip xz-utils python3 \
  libx11-6 libx11-xcb1 libxcb1 libpulse0 libgl1 libegl1 libnss3 \
  libxcomposite1 libxcursor1 libxdamage1 libxi6 libxtst6 libxrandr2 \
  libxkbfile1 libasound2 libdbus-1-3 libxkbcommon0 libxkbcommon-x11-0 \
  libxcb-cursor0 libfontconfig1 libfreetype6

echo "== Dedicated user $RUNNER_USER (no password, no sudo, kvm group)"
if ! id "$RUNNER_USER" >/dev/null 2>&1; then
  useradd --system --create-home --home-dir "$RUNNER_HOME" \
    --shell /bin/bash "$RUNNER_USER"
fi
mkdir -p "$RUNNER_HOME"
usermod -aG kvm "$RUNNER_USER"
chown -R "$RUNNER_USER:$RUNNER_USER" "$RUNNER_HOME"

echo "== Runner application (latest release, checksum verified)"
cd "$RUNNER_HOME"
if [ ! -x ./config.sh ]; then
  release_json="$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest)"
  asset_url="$(printf '%s' "$release_json" | jq -r \
    '.assets[] | select(.name | test("^actions-runner-linux-x64-[0-9.]+\\.tar\\.gz$")) | .browser_download_url' | head -1)"
  asset_digest="$(printf '%s' "$release_json" | jq -r \
    '.assets[] | select(.name | test("^actions-runner-linux-x64-[0-9.]+\\.tar\\.gz$")) | .digest' | head -1)"
  if [ -z "$asset_url" ] || [ "$asset_url" = "null" ]; then
    echo "Could not find the linux-x64 runner asset in the latest release." >&2
    exit 1
  fi
  archive="$(basename "$asset_url")"
  sudo -u "$RUNNER_USER" curl -fsSLo "$archive" "$asset_url"
  if [ -n "$asset_digest" ] && [ "$asset_digest" != "null" ]; then
    echo "${asset_digest#sha256:}  $archive" | sha256sum -c -
  else
    echo "Warning: release carries no digest, skipping checksum." >&2
  fi
  sudo -u "$RUNNER_USER" tar xzf "$archive"
  rm -f "$archive"
fi
./bin/installdependencies.sh

if [ -f .runner ]; then
  echo "== Already registered, keeping the existing registration"
elif [ -n "${RUNNER_TOKEN:-}" ]; then
  echo "== Registering $RUNNER_NAME for $REPO_URL with labels $LABELS"
  sudo -u "$RUNNER_USER" ./config.sh \
    --url "$REPO_URL" \
    --token "$RUNNER_TOKEN" \
    --name "$RUNNER_NAME" \
    --labels "$LABELS" \
    --work _work \
    --unattended \
    --replace
else
  cat >&2 <<'EOF'
== Everything is installed, registration is the one step left.
Open https://github.com/Walson-A/vasistas/settings/actions/runners/new
copy the registration token, then re-run within the hour:
  sudo RUNNER_TOKEN=<token> bash scripts/ci/install-runner.sh
EOF
  exit 2
fi

echo "== systemd service, running as $RUNNER_USER"
./svc.sh install "$RUNNER_USER" || true
./svc.sh start
./svc.sh status || true

echo "== KVM check as $RUNNER_USER"
sudo -u "$RUNNER_USER" test -r /dev/kvm -a -w /dev/kvm \
  && echo "/dev/kvm usable" \
  || echo "WARNING: /dev/kvm not usable yet; the service may need a restart after the group change: sudo ./svc.sh stop && sudo ./svc.sh start (in $RUNNER_HOME)"

echo "Done. The runner should show as Idle in Settings, Actions, Runners."
