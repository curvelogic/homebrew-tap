#!/bin/bash
#
# Regression tests for update-formulas.sh. curl and brew are replaced by
# stubs on PATH, so the tests need no network and no Homebrew. Run from
# anywhere: tests/update-formulas-test.sh

set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
failures=0

# A scratch copy of the tap, with stubbed curl and brew, per test
setup() {
    work=$(mktemp -d)
    mkdir -p "$work/bin" "$work/stub"
    cp -R "$repo_root/Formula" "$repo_root/update-formulas.sh" "$work/"

    cat > "$work/bin/curl" <<'STUB'
#!/bin/bash
# Serves releases/latest from $STUB_DIR/<repo>.json; a download writes the
# URL itself, so its checksum is known, unless the URL is listed in
# $STUB_DIR/fail.
out=""
url=""
while [ $# -gt 0 ]; do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        http*) url="$1"; shift ;;
        *) shift ;;
    esac
done
case "$url" in
    https://api.github.com/repos/curvelogic/*/releases/latest)
        repo=${url#https://api.github.com/repos/curvelogic/}
        repo=${repo%%/*}
        cat "$STUB_DIR/$repo.json"
        ;;
    *)
        if grep -qxF "$url" "$STUB_DIR/fail" 2>/dev/null; then
            exit 22
        fi
        printf '%s' "$url" > "$out"
        ;;
esac
STUB
    printf '#!/bin/bash\nexit 0\n' > "$work/bin/brew"
    chmod +x "$work/bin/curl" "$work/bin/brew"

    # fimbl is up to date unless a test says otherwise
    fimbl_version=$(grep -o 'version "[^"]*"' "$work/Formula/fimbl.rb" | cut -d'"' -f2)
    printf '{"tag_name": "%s"}\n' "$fimbl_version" > "$work/stub/fimbl.json"
}

# eucalypt release JSON for a version and a list of asset names
eucalypt_release() {
    local version="$1"
    shift
    local assets=""
    local name
    for name in "$@"; do
        assets+="${assets:+,}{\"name\": \"$name\", \"browser_download_url\": \"https://github.com/curvelogic/eucalypt/releases/download/$version/$name\"}"
    done
    printf '{"tag_name": "%s", "assets": [%s]}\n' "$version" "$assets" > "$work/stub/eucalypt.json"
}

run_script() {
    (cd "$work" && PATH="$work/bin:$PATH" STUB_DIR="$work/stub" ./update-formulas.sh) > "$work/log" 2>&1
}

check() {
    local description="$1"
    shift
    if "$@"; then
        echo "ok   - $description"
    else
        echo "FAIL - $description"
        sed 's/^/       /' "$work/log" || true
        failures=$((failures + 1))
    fi
}

fails() {
    ! "$@"
}

sha_of() {
    printf '%s' "$1" | sha256sum | cut -d' ' -f1
}

expect_asset() {
    local version="$1"
    local name="$2"
    local url="https://github.com/curvelogic/eucalypt/releases/download/$version/$name"
    grep -A1 -F "url \"$url\"" "$work/Formula/eucalypt.rb" | grep -qF "sha256 \"$(sha_of "$url")\""
}

unchanged() {
    cmp -s "$repo_root/Formula/eucalypt.rb" "$work/Formula/eucalypt.rb" &&
        cmp -s "$repo_root/Formula/fimbl.rb" "$work/Formula/fimbl.rb"
}

# 1. A release with every asset updates every platform's url and checksum
setup
eucalypt_release 99.0.0 eucalypt-aarch64-osx.tgz eucalypt-aarch64-linux.tgz eucalypt-x86_64-linux.tgz
check "full release: script succeeds" run_script
check "full release: version bumped" grep -qF 'version "99.0.0"' "$work/Formula/eucalypt.rb"
for name in eucalypt-aarch64-osx.tgz eucalypt-aarch64-linux.tgz eucalypt-x86_64-linux.tgz; do
    check "full release: $name url and sha256" expect_asset 99.0.0 "$name"
done
rm -rf "$work"

# 2. A release missing a platform's asset fails and leaves the formula alone
setup
eucalypt_release 99.0.0 eucalypt-x86_64-osx.tgz eucalypt-aarch64-linux.tgz eucalypt-x86_64-linux.tgz
check "missing asset: script fails" fails run_script
check "missing asset: formulas unchanged" unchanged
check "missing asset: error names the asset" grep -q 'no asset eucalypt-aarch64-osx.tgz' "$work/log"
rm -rf "$work"

# 3. A failed download fails and leaves the formula alone
setup
eucalypt_release 99.0.0 eucalypt-aarch64-osx.tgz eucalypt-aarch64-linux.tgz eucalypt-x86_64-linux.tgz
echo "https://github.com/curvelogic/eucalypt/releases/download/99.0.0/eucalypt-x86_64-linux.tgz" > "$work/stub/fail"
check "failed download: script fails" fails run_script
check "failed download: formulas unchanged" unchanged
rm -rf "$work"

# 4. An up-to-date formula is left alone and the script succeeds
setup
current=$(grep -o 'version "[^"]*"' "$work/Formula/eucalypt.rb" | cut -d'"' -f2)
eucalypt_release "$current" eucalypt-aarch64-osx.tgz eucalypt-aarch64-linux.tgz eucalypt-x86_64-linux.tgz
check "up to date: script succeeds" run_script
check "up to date: formulas unchanged" unchanged
rm -rf "$work"

if [ "$failures" -ne 0 ]; then
    echo "$failures check(s) failed"
    exit 1
fi
echo "all checks passed"
