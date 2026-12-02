#!/usr/bin/env bash
set -Eeuo pipefail

REPO_RAW="https://raw.githubusercontent.com/thuy0373244479-alt/create-mc-server/veltrex-v2-bootstrap/veltrex-v2-bootstrap"
ROOT="${1:-/workspaces/create-mc-server}"
STAMP="$(date +%Y%m%d-%H%M%S)"
TMP="$(mktemp -d /tmp/veltrex-v2-bootstrap.XXXXXX)"
KEEP_TMP=0
cleanup() { if [ "$KEEP_TMP" = "0" ]; then rm -rf "$TMP"; else echo "Installer temp retained: $TMP"; fi; }
trap cleanup EXIT

fail() { echo "ERROR: $*" >&2; exit 1; }

[ -d "$ROOT" ] || fail "Không tìm thấy thư mục project: $ROOT"
command -v curl >/dev/null 2>&1 || fail "Cần curl."
command -v unzip >/dev/null 2>&1 || fail "Cần unzip."
command -v base64 >/dev/null 2>&1 || fail "Cần base64."
command -v node >/dev/null 2>&1 || fail "Cần Node.js."
command -v npm >/dev/null 2>&1 || fail "Cần npm."
command -v docker >/dev/null 2>&1 || fail "Cần Docker."
NODE_MAJOR="$(node -p 'Number(process.versions.node.split(".")[0])')"
[ "$NODE_MAJOR" -ge 20 ] || fail "Cần Node.js 20 trở lên."
docker info >/dev/null 2>&1 || fail "Docker chưa chạy. Chưa có dữ liệu nào bị xoá."

FILES=(
  part01.b64 part02.b64 part03.b64 part04.b64
  p05a.b64 p05b.b64 p06a.b64 p06b.b64
  p07a.b64 p07b.b64 p08a.b64 p08b.b64
  p09a.b64 p09b.b64 p10a.b64 p10b.b64
  p11a.b64 p11b1.b64 p11c1.b64 p11c2.b64 p11c3.b64
)

printf '\n=== VELTREX HOSTING V2 · AUTO SETUP ===\n'
printf 'Project: %s\n' "$ROOT"
printf 'Đang lấy source V2 từ nhánh bootstrap riêng...\n'
: > "$TMP/bundle.b64"
for file in "${FILES[@]}"; do
  curl --fail --silent --show-error --location --retry 3 \
    "$REPO_RAW/$file" -o "$TMP/$file" || fail "Không tải được $file"
  tr -d '\r\n' < "$TMP/$file" >> "$TMP/bundle.b64"
done

B64_SIZE="$(wc -c < "$TMP/bundle.b64" | tr -d ' ')"
[ "$B64_SIZE" = "43428" ] || fail "Bundle không đủ dữ liệu (base64 length=$B64_SIZE; mong đợi 43428). Dừng trước khi xoá."
base64 -d "$TMP/bundle.b64" > "$TMP/veltrex-v2-bundle.zip" || fail "Giải mã bundle thất bại."
unzip -tq "$TMP/veltrex-v2-bundle.zip" || fail "ZIP lỗi checksum. Dừng trước khi xoá."
unzip -q "$TMP/veltrex-v2-bundle.zip" -d "$TMP/unpacked"
BUNDLE="$TMP/unpacked/veltrex-v2"
[ -f "$BUNDLE/install.sh" ] || fail "Không tìm thấy installer trong bundle."
[ -f "$BUNDLE/server.js" ] || fail "Thiếu server.js trong bundle."
[ -f "$BUNDLE/node-agent.js" ] || fail "Thiếu node-agent.js trong bundle."
[ -f "$BUNDLE/package.json" ] || fail "Thiếu package.json trong bundle."

printf '\nCác dữ liệu sẽ được reset khỏi project đang chạy:\n'
printf ' - Database V1/V2 và tài khoản cũ\n'
printf ' - Toàn bộ world/server files, plugins, configs, logs\n'
printf ' - Backup và thùng rác Minecraft\n'
printf ' - Container có tên bắt đầu bằng veltrex-\n'
printf ' - Thư mục mc-node cũ và backup source rời trong project\n'
printf '\nTrước khi reset, data/ và mc-node/ sẽ được nén backup trong /tmp.\n'
printf 'Source code cũ sẽ được installer backup riêng trong /tmp.\n'
printf 'File .env sẽ được giữ để không mất SESSION_SECRET hiện tại.\n\n'
read -r -p 'Nhập RESET-ALL-VELTREX để xác nhận reset và cài mới: ' CONFIRM
[ "$CONFIRM" = "RESET-ALL-VELTREX" ] || { echo 'Đã huỷ; chưa xoá dữ liệu.'; exit 0; }

cd "$ROOT"
BACKUP_ITEMS=()
[ -d data ] && BACKUP_ITEMS+=(data)
[ -d mc-node ] && BACKUP_ITEMS+=(mc-node)
[ -f .env ] && BACKUP_ITEMS+=(.env)
if [ "${#BACKUP_ITEMS[@]}" -gt 0 ]; then
  DATA_BACKUP="/tmp/veltrex-reset-data-${STAMP}.tar.gz"
  tar -czf "$DATA_BACKUP" "${BACKUP_ITEMS[@]}"
  chmod 600 "$DATA_BACKUP"
  echo "Đã backup dữ liệu cũ: $DATA_BACKUP"
fi

OLD_CONTAINERS="$(docker ps -aq --filter 'name=^/veltrex-' || true)"
if [ -n "$OLD_CONTAINERS" ]; then
  while IFS= read -r id; do
    [ -n "$id" ] && docker rm -f "$id" >/dev/null
  done <<< "$OLD_CONTAINERS"
fi

# Runtime-only reset. Old data has already been backed up above.
rm -rf -- "$ROOT/data" "$ROOT/mc-node" "$ROOT/node_modules"
rm -f -- "$ROOT/package-lock.json"
mkdir -p "$ROOT/data"
find "$ROOT" -maxdepth 1 -type f \( \
  -name 'server.js.backup-*' -o -name 'server.js.before-*' -o \
  -name 'veltrex-source-code*.zip' -o -name 'veltrex-v2-bundle.zip' \
\) -delete

# Install V2 while keeping .env; install.sh also backs up existing source code.
bash "$BUNDLE/install.sh" "$ROOT"
cd "$ROOT"
node --check server.js
node --check node-agent.js
npm run check

printf '\n=== VELTREX V2 INSTALLED ===\n'
printf 'Resource target: 16 GB RAM · 400%% CPU · 32 GB total disk\n'
printf 'Region label: Vietnam · Ho Chi Minh City (label only; Codespaces physical location is not guaranteed)\n'
printf 'Database: data/veltrex-v2.db (fresh on first startup)\n'
printf 'Old data backup: %s\n' "${DATA_BACKUP:-none}"
printf 'Opening panel on port 3000...\n\n'
npm start
