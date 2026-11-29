#!/usr/bin/env bash
# ABOUTME: Pushes Apple signing secrets from the apple-developer-signing keychain
# ABOUTME: service to this repo's GitHub Actions secrets. Idempotent.
set -euo pipefail

SERVICE="apple-developer-signing"
OWNER="tednaleid"
REPO="muto"

DRY_RUN=0
FORCE=0
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        --force)   FORCE=1 ;;
        -h|--help) echo "Usage: $0 [--dry-run] [--force]"; exit 0 ;;
        *) echo "Unknown arg: $arg" >&2; exit 2 ;;
    esac
done

# -- Preflight --

command -v gh >/dev/null || { echo "Error: gh CLI required. Install with: brew install gh" >&2; exit 1; }
gh auth status &>/dev/null || { echo "Error: not authenticated with gh. Run: gh auth login" >&2; exit 1; }

# -- Check existing secrets on GitHub --

existing=$(gh secret list --repo "$OWNER/$REPO" --json name -q '.[].name' 2>/dev/null || true)

want=(APPLE_ID APPLE_TEAM_ID APPLE_APP_SPECIFIC_PASSWORD APPLE_CERTIFICATE APPLE_CERTIFICATE_PASSWORD)
missing=()
for name in "${want[@]}"; do
    if [[ "$FORCE" == 1 ]] || ! grep -Fxq "$name" <<<"$existing"; then
        missing+=("$name")
    fi
done

if [[ ${#missing[@]} -eq 0 ]]; then
    echo "All Apple secrets already set on $OWNER/$REPO. Use --force to overwrite."
    exit 0
fi

echo "Will set on $OWNER/$REPO: ${missing[*]}"

if [[ "$DRY_RUN" == 1 ]]; then
    echo "(dry run -- not reading keychain, not calling gh secret set or security export)"
    exit 0
fi

# -- Read keychain --

apple_id=$(security find-generic-password -s "$SERVICE" -a APPLE_ID -w 2>/dev/null) \
    || { echo "APPLE_ID not in keychain. Run ./scripts/seed-apple-keychain.sh first" >&2; exit 1; }
asp=$(security find-generic-password -s "$SERVICE" -a APPLE_APP_SPECIFIC_PASSWORD -w 2>/dev/null) \
    || { echo "APPLE_APP_SPECIFIC_PASSWORD not in keychain. Run ./scripts/seed-apple-keychain.sh first" >&2; exit 1; }

# -- Find the Developer ID identity, and derive the team ID from it --

LOGIN_KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

identity_line=$(security find-identity -v -p codesigning "$LOGIN_KEYCHAIN" 2>/dev/null \
    | grep "Developer ID Application" | head -1 || true)
[[ -z "$identity_line" ]] && { echo "No Developer ID Application identity in the login keychain" >&2; exit 1; }
identity_hash=$(echo "$identity_line" | awk '{print $2}')
team_id=$(echo "$identity_line" | sed -E 's/.*\(([A-Z0-9]{10})\).*/\1/')

echo "Using identity: $(echo "$identity_line" | sed -E 's/^[^"]*"([^"]*)".*/\1/')"
echo "Using team ID: $team_id"

# The SHA-1 hashes of the identities in keychain $1, one per line.
identity_hashes() {
    security find-identity "$1" | grep -oE '[0-9A-F]{40}' | sort -u
}

# Writes a p12 that holds only the identity with hash $2 from keychain $1 to file $3, with password $4.
# `security export` cannot choose one identity, so every identity goes into a scratch keychain,
# the others are deleted from the scratch keychain, and the one that is left is exported.
# The scratch keychain is at $scratch_keychain, which the caller removes.
export_one_identity() {
    local source="$1" hash="$2" out="$3" pass="$4"
    local scratch_pass other
    scratch_pass=$(openssl rand -hex 16)

    security create-keychain -p "$scratch_pass" "$scratch_keychain"
    security unlock-keychain -p "$scratch_pass" "$scratch_keychain"

    security export -k "$source" -t identities -f pkcs12 -P "$pass" -o "$out"
    security import "$out" -k "$scratch_keychain" -f pkcs12 -P "$pass" -A >/dev/null
    rm -f "$out"

    for other in $(identity_hashes "$scratch_keychain"); do
        [[ "$other" == "$hash" ]] || security delete-identity -Z "$other" "$scratch_keychain" >/dev/null
    done
    if [[ "$(identity_hashes "$scratch_keychain")" != "$hash" ]]; then
        echo "The scratch keychain does not hold exactly the identity $hash; nothing exported" >&2
        return 1
    fi

    security export -k "$scratch_keychain" -t identities -f pkcs12 -P "$pass" -o "$out"
}

# -- Export cert if needed --

need_cert=0
for name in "${missing[@]}"; do
    [[ "$name" == APPLE_CERTIFICATE || "$name" == APPLE_CERTIFICATE_PASSWORD ]] && need_cert=1
done

if [[ "$need_cert" == 1 ]]; then
    export_pass=$(openssl rand -base64 32)
    scratch_dir=$(mktemp -d -t apple-cert)
    scratch_keychain="$scratch_dir/export.keychain-db"
    tmp_p12="$scratch_dir/identity.p12"
    trap 'security delete-keychain "$scratch_keychain" 2>/dev/null || true; rm -f "$tmp_p12"; rmdir "$scratch_dir" 2>/dev/null || true' EXIT

    echo "Exporting Developer ID Application identity to temporary p12..."
    echo "(You may see a keychain access prompt for each identity in the login keychain -- click 'Always Allow'.)"
    export_one_identity "$LOGIN_KEYCHAIN" "$identity_hash" "$tmp_p12" "$export_pass"
    cert_b64=$(base64 < "$tmp_p12")
fi

# -- Push secrets --

for name in "${missing[@]}"; do
    case "$name" in
        APPLE_ID)                    val="$apple_id" ;;
        APPLE_TEAM_ID)               val="$team_id" ;;
        APPLE_APP_SPECIFIC_PASSWORD) val="$asp" ;;
        APPLE_CERTIFICATE)           val="$cert_b64" ;;
        APPLE_CERTIFICATE_PASSWORD)  val="$export_pass" ;;
    esac
    echo "  Setting $name..."
    printf '%s' "$val" | gh secret set "$name" --repo "$OWNER/$REPO"
done

echo
echo "Done. $OWNER/$REPO has ${#missing[@]} Apple signing secret(s) set."
