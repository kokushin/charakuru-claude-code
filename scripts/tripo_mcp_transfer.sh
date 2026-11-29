#!/usr/bin/env bash
# Usage: tripo_mcp_transfer.sh put <local_file>   < curl config (url + header lines from the upload grant)
#        tripo_mcp_transfer.sh get <new_out_file> < curl config (url line of the signed download link)
# Moves bytes to or from the signed URLs returned by the Tripo Studio MCP without putting the URL on the command
# line or in the output. The config on stdin accepts only lines of the form  url = "..."  and  header = "...".
# put: PUTs the exact bytes of <local_file>; a Content-Type header is required. Redirects are refused.
# get: downloads over HTTPS with HTTP/2 (Tripo's own check: a fresh link that returned 403 to Python worked with
#      curl --http2) to <new_out_file>, which must not exist yet; nothing existing is overwritten.
# Prints the HTTP status, size, SHA256 and, for get, the detected file type (fbx, glb, zip, png, jpg, webp).
# Runs on macOS's stock bash 3.2 and on Git Bash for Windows.
set -euo pipefail
usage() { echo "usage: tripo_mcp_transfer.sh put <local_file> | get <new_out_file>  (curl config on stdin)" >&2; exit 2; }
[ $# -eq 2 ] || usage
MODE="$1"; F="$2"
sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -c1-64; }
ftype() {
  h="$(od -An -tx1 -N18 "$1" | tr -d ' \n')"
  case "$h" in
    4b61796461726120464258204269*) echo fbx ;;   # "Kaydara FBX Bi"
    676c5446*) echo glb ;;                       # "glTF"
    504b0304*) echo zip ;;
    89504e47*) echo png ;;
    ffd8ff*) echo jpg ;;
    52494646????????57454250*) echo webp ;;
    *) echo unknown ;;
  esac
}
CFG="$(cat)"
[ -n "$CFG" ] || { echo "EMPTY CONFIG on stdin" >&2; exit 2; }
URLS=0; CT=0
while IFS= read -r line; do
  case "$line" in
    '') ;;
    'url = "https://'*'"') URLS=$((URLS + 1)) ;;
    'header = "'*'"') case "$line" in 'header = "'[Cc][Oo][Nn][Tt][Ee][Nn][Tt]-[Tt][Yy][Pp][Ee]:*) CT=1 ;; esac ;;
    *) echo "REJECTED CONFIG LINE (only url = \"https://...\" and header = \"...\" are allowed)" >&2; exit 2 ;;
  esac
done <<EOF
$CFG
EOF
[ "$URLS" -eq 1 ] || { echo "NEED EXACTLY ONE https url LINE (found $URLS)" >&2; exit 2; }
case "$MODE" in
  put)
    [ -f "$F" ] || { echo "MISSING $F" >&2; exit 1; }
    [ "$CT" -eq 1 ] || { echo "MISSING Content-Type header (images: their MIME type; models: application/octet-stream)" >&2; exit 2; }
    CODE="$(printf '%s\n' "$CFG" | curl --disable --config - --silent --show-error --proto =https --max-redirs 0 \
      --upload-file "$F" --output /dev/null --write-out '%{http_code}')" || { echo "PUT FAILED (curl exit $?)" >&2; exit 1; }
    case "$CODE" in
      2??) ;;
      3??) echo "PUT HTTP $CODE REDIRECT REFUSED (not uploaded; check the grant instead of following it)" >&2; exit 1 ;;
      *) echo "PUT HTTP $CODE (not uploaded; request a fresh grant if it expired)" >&2; exit 1 ;;
    esac
    echo "PUT HTTP $CODE SIZE $(wc -c < "$F" | tr -d ' ') SHA256 $(sha256 "$F") $F"
    ;;
  get)
    [ ! -e "$F" ] || { echo "EXISTS $F (choose a new name; nothing is overwritten)" >&2; exit 1; }
    [ ! -e "$F.part" ] || { echo "EXISTS $F.part (left from an earlier attempt; remove it yourself after checking)" >&2; exit 1; }
    mkdir -p "$(dirname "$F")"
    CODE="$(printf '%s\n' "$CFG" | curl --disable --config - --http2 --fail --silent --show-error --proto =https \
      --location --proto-redir =https --max-redirs 3 --output "$F.part" --write-out '%{http_code}')" \
      || { rm -f "$F.part"; echo "GET FAILED (HTTP ${CODE:-?}; if the link expired, read the same asset or export again for a new one)" >&2; exit 1; }
    [ -s "$F.part" ] || { rm -f "$F.part"; echo "GET EMPTY BODY (HTTP $CODE)" >&2; exit 1; }
    mv "$F.part" "$F"
    echo "GET HTTP $CODE TYPE $(ftype "$F") SIZE $(wc -c < "$F" | tr -d ' ') SHA256 $(sha256 "$F") $F"
    ;;
  *) usage ;;
esac
