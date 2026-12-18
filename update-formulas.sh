#!/bin/bash

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to log messages
log() {
    echo -e "${GREEN}[$(date '+%Y-%m-%d %H:%M:%S')] $1${NC}"
}

warn() {
    echo -e "${YELLOW}[$(date '+%Y-%m-%d %H:%M:%S')] $1${NC}"
}

error() {
    echo -e "${RED}[$(date '+%Y-%m-%d %H:%M:%S')] $1${NC}"
}

# Check if required tools are available
check_dependencies() {
    local missing_deps=()
    
    if ! command -v jq &> /dev/null; then
        missing_deps+=("jq")
    fi
    
    if ! command -v curl &> /dev/null; then
        missing_deps+=("curl")
    fi
    
    if ! command -v brew &> /dev/null; then
        missing_deps+=("brew")
    fi
    
    if [ ${#missing_deps[@]} -ne 0 ]; then
        error "Missing required dependencies: ${missing_deps[*]}"
        error "Please install them and try again"
        exit 1
    fi
}

# Return codes of the update_* functions. Anything else is an error.
UP_TO_DATE=0
UPDATED=10

# Assets the eucalypt formula installs, one per platform block. Each must
# exist in the release and have a url line in Formula/eucalypt.rb.
EUCALYPT_ASSETS=("aarch64-osx" "aarch64-linux" "x86_64-linux")

# Calculate SHA256 for a URL; fails if the download fails
calculate_sha256() {
    local url="$1"
    local temp_file
    local sha256

    temp_file=$(mktemp)

    log "Downloading $url to calculate SHA256" >&2
    if ! curl -fsSL "$url" -o "$temp_file"; then
        rm -f "$temp_file"
        error "Download failed: $url" >&2
        return 1
    fi

    if command -v shasum &> /dev/null; then
        sha256=$(shasum -a 256 "$temp_file" | cut -d' ' -f1)
    else
        sha256=$(sha256sum "$temp_file" | cut -d' ' -f1)
    fi

    rm -f "$temp_file"
    echo "$sha256"
}

# Replace the url line ending in "/<asset_file>" and the sha256 line that
# follows it. Fails unless exactly one url line matched.
replace_asset() {
    local formula_file="$1"
    local asset_file="$2"
    local download_url="$3"
    local sha256="$4"
    local temp_file

    temp_file=$(mktemp)
    if ! awk -v asset="/$asset_file\"" -v url="$download_url" -v sha="$sha256" '
        BEGIN { matched = 0; pending = 0 }
        /^[[:space:]]*url "/ && index($0, asset) > 0 {
            sub(/url "[^"]*"/, "url \"" url "\"")
            matched++
            pending = 1
            print
            next
        }
        pending && /^[[:space:]]*sha256 "/ {
            sub(/sha256 "[^"]*"/, "sha256 \"" sha "\"")
            pending = 0
        }
        { print }
        END { exit (matched == 1 && pending == 0) ? 0 : 1 }
    ' "$formula_file" > "$temp_file"; then
        rm -f "$temp_file"
        error "Formula $formula_file has no single url/sha256 pair for $asset_file"
        return 1
    fi
    mv "$temp_file" "$formula_file"
}

# Update eucalypt formula
update_eucalypt() {
    local formula_file="Formula/eucalypt.rb"
    local current_version
    local latest_version
    local release_json
    local asset
    local asset_file
    local download_url
    local sha256
    local work_file

    log "Updating eucalypt formula"

    current_version=$(grep -o 'version "[^"]*"' "$formula_file" | sed 's/version "\(.*\)"/\1/')
    log "Current eucalypt version: $current_version"

    if ! release_json=$(curl -fsSL "https://api.github.com/repos/curvelogic/eucalypt/releases/latest"); then
        error "Could not fetch the latest eucalypt release"
        return 1
    fi
    latest_version=$(jq -r '.tag_name' <<< "$release_json")

    if [ -z "$latest_version" ] || [ "$latest_version" = "null" ]; then
        error "Could not get latest version for eucalypt"
        return 1
    fi

    log "Latest eucalypt version: $latest_version"

    if [ "$current_version" = "$latest_version" ]; then
        log "Eucalypt is already up to date"
        return "$UP_TO_DATE"
    fi

    # Edit a copy, so a failure part-way leaves the formula untouched
    work_file=$(mktemp)
    cp "$formula_file" "$work_file"

    for asset in "${EUCALYPT_ASSETS[@]}"; do
        asset_file="eucalypt-$asset.tgz"
        download_url=$(jq -r --arg name "$asset_file" \
            '[.assets[] | select(.name == $name) | .browser_download_url] | first // empty' \
            <<< "$release_json")

        if [ -z "$download_url" ]; then
            error "Release $latest_version has no asset $asset_file"
            rm -f "$work_file"
            return 1
        fi

        log "Download URL: $download_url"
        if ! sha256=$(calculate_sha256 "$download_url"); then
            rm -f "$work_file"
            return 1
        fi
        log "SHA256: $sha256"

        if ! replace_asset "$work_file" "$asset_file" "$download_url" "$sha256"; then
            rm -f "$work_file"
            return 1
        fi
    done

    sed -i.bak "s/version \"[^\"]*\"/version \"$latest_version\"/" "$work_file"
    rm -f "$work_file.bak"

    # Every url must now point at the new release
    if grep -E '^[[:space:]]*url "' "$work_file" | grep -qv "/download/$latest_version/"; then
        error "Formula still has a url outside release $latest_version; not updating"
        rm -f "$work_file"
        return 1
    fi

    mv "$work_file" "$formula_file"
    log "Eucalypt formula updated to version $latest_version"
    return "$UPDATED"
}

# Update fimbl formula
update_fimbl() {
    local formula_file="Formula/fimbl.rb"
    local current_version
    local latest_version
    local download_url
    local sha256

    log "Updating fimbl formula"

    current_version=$(grep -o 'version "[^"]*"' "$formula_file" | sed 's/version "\(.*\)"/\1/')
    log "Current fimbl version: $current_version"

    if ! latest_version=$(curl -fsSL "https://api.github.com/repos/curvelogic/fimbl/releases/latest" | jq -r '.tag_name'); then
        error "Could not fetch the latest fimbl release"
        return 1
    fi

    if [ -z "$latest_version" ] || [ "$latest_version" = "null" ]; then
        error "Could not get latest version for fimbl"
        return 1
    fi

    log "Latest fimbl version: $latest_version"

    if [ "$current_version" = "$latest_version" ]; then
        log "Fimbl is already up to date"
        return "$UP_TO_DATE"
    fi

    # Source tarball, the archive format the formula already uses
    download_url="https://github.com/curvelogic/fimbl/archive/refs/tags/$latest_version.tar.gz"

    log "Download URL: $download_url"

    if ! sha256=$(calculate_sha256 "$download_url"); then
        return 1
    fi
    log "SHA256: $sha256"

    log "Updating $formula_file"
    sed -i.bak "s|url \"[^\"]*\"|url \"$download_url\"|" "$formula_file"
    sed -i.bak "s/sha256 \"[^\"]*\"/sha256 \"$sha256\"/" "$formula_file"
    sed -i.bak "s/version \"[^\"]*\"/version \"$latest_version\"/" "$formula_file"

    rm -f "$formula_file.bak"

    log "Fimbl formula updated to version $latest_version"
    return "$UPDATED"
}

# Run an update function and record the outcome: up to date, updated, or failed
run_update() {
    local name="$1"
    local formula="$2"
    local rc=0

    "update_$name" || rc=$?
    case "$rc" in
        "$UP_TO_DATE")
            ;;
        "$UPDATED")
            updated_formulas+=("$formula")
            ;;
        *)
            error "Updating $name failed; $formula is unchanged"
            update_failed=true
            ;;
    esac
}

# Test a formula
test_formula() {
    local formula_file="$1"
    local formula_name
    
    formula_name=$(basename "$formula_file" .rb)
    
    log "Testing $formula_name formula"
    
    # Audit the formula
    if ! brew audit --strict "$formula_name"; then
        warn "Formula audit had issues for $formula_name (continuing anyway)"
    fi
    
    # Style check and auto-fix
    if ! brew style "$formula_file"; then
        warn "Style issues found in $formula_name, attempting to auto-fix"
        brew style --fix "$formula_file" || true
        if ! brew style "$formula_file"; then
            error "Formula style check failed for $formula_name even after auto-fix"
            return 1
        else
            log "Auto-fix successful for $formula_name"
        fi
    fi
    
    log "Running functional tests for $formula_name"
    
    # Uninstall if already installed
    if brew list "$formula_name" &>/dev/null; then
        log "Uninstalling existing $formula_name"
        brew uninstall "$formula_name" || true
    fi
    
    # Install the formula
    log "Installing $formula_name from updated formula"
    if ! brew install --build-from-source "$formula_file"; then
        error "Failed to install $formula_name"
        return 1
    fi
    
    # Run the formula's built-in test
    log "Running built-in test for $formula_name"
    if ! brew test "$formula_name"; then
        error "Built-in test failed for $formula_name"
        # Clean up on test failure
        log "Cleaning up - uninstalling $formula_name after test failure"
        brew uninstall "$formula_name" || true
        return 1
    fi
    
    # Additional functional tests
    case "$formula_name" in
        "eucalypt")
            log "Testing eucalypt binary functionality"
            if ! eu --version >/dev/null 2>&1; then
                error "eucalypt binary (eu) is not working"
                # Clean up on functional test failure
                log "Cleaning up - uninstalling $formula_name after functional test failure"
                brew uninstall "$formula_name" || true
                return 1
            fi
            log "eucalypt binary is working correctly"
            ;;
        "fimbl")
            log "Testing fimbl binary functionality"
            if ! fimbl --version >/dev/null 2>&1; then
                error "fimbl binary is not working"
                # Clean up on functional test failure
                log "Cleaning up - uninstalling $formula_name after functional test failure"
                brew uninstall "$formula_name" || true
                return 1
            fi
            log "fimbl binary is working correctly"
            ;;
    esac
    
    log "Formula $formula_name passed all tests"
    
    # Clean up - uninstall the formula after successful testing
    log "Cleaning up - uninstalling $formula_name after successful test"
    brew uninstall "$formula_name" || true
    
    return 0
}

# Test a formula (audit and style only)
test_formula_audit_only() {
    local formula_file="$1"
    local formula_name
    
    formula_name=$(basename "$formula_file" .rb)
    
    log "Testing $formula_name formula (audit only)"
    
    # Audit the formula
    if ! brew audit --strict "$formula_name"; then
        warn "Formula audit had issues for $formula_name (continuing anyway)"
    fi
    
    # Style check and auto-fix
    if ! brew style "$formula_file"; then
        warn "Style issues found in $formula_name, attempting to auto-fix"
        brew style --fix "$formula_file" || true
        if ! brew style "$formula_file"; then
            error "Formula style check failed for $formula_name even after auto-fix"
            return 1
        else
            log "Auto-fix successful for $formula_name"
        fi
    fi
    
    log "Formula $formula_name passed style checks (use --test for full functional testing)"
    return 0
}

# Main execution
main() {
    local updated_formulas=()
    local update_failed=false
    local run_full_tests=false
    
    # Parse command line arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --test)
                run_full_tests=true
                shift
                ;;
            --help)
                echo "Usage: $0 [--test] [--help]"
                echo "  --test    Run full functional tests (install and test updated formulas)"
                echo "  --help    Show this help message"
                exit 0
                ;;
            *)
                error "Unknown option: $1"
                exit 1
                ;;
        esac
    done
    
    log "Starting formula update process"
    if [ "$run_full_tests" = true ]; then
        log "Full functional testing enabled"
    else
        log "Running in audit-only mode (use --test for full functional tests)"
    fi
    
    check_dependencies
    
    run_update eucalypt "Formula/eucalypt.rb"
    run_update fimbl "Formula/fimbl.rb"

    # Test updated formulas
    if [ ${#updated_formulas[@]} -eq 0 ]; then
        if [ "$update_failed" = true ]; then
            error "No formulas were updated, and at least one update failed"
            return 1
        fi
        log "No formulas were updated"
        return 0
    fi
    
    log "Testing updated formulas: ${updated_formulas[*]}"
    
    local test_failed=false
    for formula in "${updated_formulas[@]}"; do
        if [ "$run_full_tests" = true ]; then
            if ! test_formula "$formula"; then
                test_failed=true
            fi
        else
            if ! test_formula_audit_only "$formula"; then
                test_failed=true
            fi
        fi
    done
    
    if [ "$test_failed" = true ]; then
        error "Some formula tests failed"
        return 1
    fi

    if [ "$update_failed" = true ]; then
        error "Updated formulas: ${updated_formulas[*]}, but at least one update failed"
        return 1
    fi
    
    log "All updated formulas passed tests"
    log "Updated formulas: ${updated_formulas[*]}"
    
    return 0
}

# Run main function
if [ "$0" = "${BASH_SOURCE[0]}" ]; then
    main "$@"
fi