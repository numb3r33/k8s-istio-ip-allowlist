#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"

HOST="${HOST:-model.localtest.me}"
CIDR="${1:-auto}"

if [[ "$CIDR" == "auto" ]]; then
  echo "[*] Auto-detecting client-allowed Pod IP in namespace ml-demo..."
  IP=$(kubectl -n ml-demo get pod client-allowed -o jsonpath='{.status.podIP}')
  if [[ -z "$IP" ]]; then
    echo "client-allowed pod not ready yet. Try again in a few seconds." >&2
    exit 1
  fi
  CIDR="${IP}/32"
fi

echo "[*] Using ALLOWED_CIDR=${CIDR} ; HOST=${HOST}"

GEN_DIR="$ROOT/.generated"
mkdir -p "$GEN_DIR"

TEMPLATE="$ROOT/istio/authz-allowlist.tmpl.yaml"
OUT="$GEN_DIR/authz-allowlist.yaml"

sed \
  -e "s|{{ALLOWED_CIDR}}|${CIDR}|g" \
  -e "s|{{HOST}}|${HOST}|g" \
  "$TEMPLATE" > "$OUT"

echo "[*] Rendering to $OUT:"
cat "$OUT"
echo

echo "[*] Applying AuthorizationPolicy..."
kubectl apply -f "$OUT"
kubectl -n istio-system get authorizationpolicy edge-allowlist -o yaml | sed -n '1,120p' || true
