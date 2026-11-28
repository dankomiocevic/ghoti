#!/usr/bin/env bash
# Starts the Docker image given as the first argument and checks that it
# answers from outside the container, first with the configuration baked into
# the image and then with one mounted over it. Used by the docker job of the
# Pull Request workflow, it also works locally after `make docker`:
#
#   ./scripts/docker-smoke.sh ghoti:dev
set -euo pipefail

IMAGE="${1:?usage: $0 <image>}"
PORT="${PORT:-19090}"
NAME="ghoti-smoke-$$"
# The mounted config has to live where the Docker daemon can see it. Colima
# and other macOS VMs only share the home directory, not the system temporary
# directory, so the work directory is created under $HOME.
WORK="$(mktemp -d "${HOME}/.ghoti-smoke.XXXXXX")"

cleanup() {
  docker rm -f "${NAME}" >/dev/null 2>&1 || true
  rm -rf "${WORK}"
}
trap cleanup EXIT

# Sends one command on a new connection and prints the first line answered.
send() {
  local reply
  exec 3<>"/dev/tcp/127.0.0.1/${PORT}"
  printf '%s\n' "$1" >&3
  IFS= read -r -t 5 reply <&3 || true
  exec 3<&- 3>&-
  printf '%s' "${reply%$'\r'}"
}

expect() {
  local got
  got="$(send "$1")"
  if [[ "${got}" != "$2" ]]; then
    echo "FAIL ${1}: got '${got}', expected '$2'"
    docker logs "${NAME}" || true
    exit 1
  fi
  echo "ok   ${1} -> ${got}"
}

start() {
  docker rm -f "${NAME}" >/dev/null 2>&1 || true
  docker run -d --name "${NAME}" -p "127.0.0.1:${PORT}:9090" "$@" "${IMAGE}" >/dev/null
  for _ in $(seq 1 50); do
    if (exec 3<>"/dev/tcp/127.0.0.1/${PORT}") 2>/dev/null; then
      return 0
    fi
    sleep 0.2
  done
  echo "FAIL the server did not start listening"
  docker logs "${NAME}" || true
  exit 1
}

echo "Default configuration"
start
expect "w000hello" "v000hello"
expect "r000" "v000hello"
expect "r001" "v0011"
expect "r001" "v0012"

echo "Logs are JSON"
docker logs "${NAME}" 2>&1 | head -1 | grep -q '^{' || { echo "FAIL logs are not JSON"; docker logs "${NAME}"; exit 1; }
echo "ok"

echo "Mounted configuration"
cat > "${WORK}/config.yaml" <<'YAML'
slot_042:
  kind: atomic
YAML
chmod 644 "${WORK}/config.yaml"
start -v "${WORK}/config.yaml:/etc/ghoti/config.yaml:ro"
expect "r042" "v0421"
# Slot 000 only exists in the default configuration, so it answers 005
# (MISSING_SLOT).
expect "r000" "e000005"

echo "All checks passed"
