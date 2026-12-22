#!/bin/sh
# Runs the unmodified release in an isolated, disposable HOME.
set -eu
cd "$(dirname "$0")/.."
root="$PWD"
test -x .work/linux/lib/koreader/luajit || python3 scripts/fetch.py linux
shots="${SHOT_DIR:-$root/.work/shots}"
plugin="${PLUGIN_DIR:-$root/books.koplugin}"
mkdir -p "$shots" .work/fixtures
if [ "${FIXTURES_READY:-0}" != 1 ]; then python3 tests/fixtures.py .work/fixtures; fi
scenario="${1:-smoke}"
book="${2:-}"
case "$scenario" in *[!a-zA-Z0-9_-]*) exit 2;; esac
set --
case "$scenario" in
  ai*|assistant*)
    if [ "${FIXTURES_READY:-0}" != 1 ]; then python3 scripts/fetch.py assistant; fi
    set -- --mount "type=bind,src=$root/.work/assistant-821a3dce3b8bc2f2/assistant.koplugin,dst=/assistant,readonly"
    ;;
esac
docker run --rm --user "$(id -u):$(id -g)" "$@" --network none --cap-drop ALL --security-opt no-new-privileges \
  --read-only --tmpfs /tmp:rw,nosuid,size=640m \
  --mount "type=bind,src=$root/.work/linux/lib/koreader,dst=/ko,readonly" \
  --mount "type=bind,src=$root/.work/fixtures,dst=/fixtures,readonly" \
  --mount "type=bind,src=$root/tests,dst=/tests,readonly" \
  --mount "type=bind,src=$plugin,dst=/plugin,readonly" \
  --mount "type=bind,src=$shots,dst=/out" \
  -e KO_HOME=/tmp/kohome -e HOME=/tmp -e SDL_VIDEO_DRIVER=dummy -e SDL_RENDER_DRIVER=software \
  -e EMULATE_BW_SCREEN=1 -e EMULATE_BB_TYPE="${BB_TYPE:-BB8}" \
  -e EMULATE_READER_W="${WIDTH:-1272}" -e EMULATE_READER_H="${HEIGHT:-1696}" \
  -e TEST_PROFILE="${TEST_PROFILE:-default}" -e TEST_CASE="$scenario" -e START_FILE="$book" -w /ko \
  --platform linux/arm64 debian:bookworm-slim sh /tests/boot.sh
