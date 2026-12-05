#!/usr/bin/env bash

set -u

START_TIME=$(date +%s)

DEPTH="${DEPTH:-}"
RETRIES=3

SUCCEEDED=()
FAILED=()
SKIPPED=()

# =====================================================
# Helpers
# =====================================================

success() {
    echo "✅ $1"
    SUCCEEDED+=("$1")
}

fail() {
    echo "❌ $1"
    FAILED+=("$1")
}

skip() {
    echo "⚠️  $1"
    SKIPPED+=("$1")
}

# =====================================================
# Sanity Checks
# =====================================================

echo
echo "========================================"
echo "        FOGOS SOURCE SETUP V2"
echo "========================================"
echo

if ! command -v git >/dev/null 2>&1; then
    echo "ERROR: git not installed"
    exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
    echo "ERROR: curl not installed"
    exit 1
fi

if [ ! -d .repo ] && [ ! -d build ]; then
    echo "WARNING: This doesn't appear to be a ROM source root."
    echo "Current directory: $(pwd)"

    read -r -p "Continue anyway? [y/N] " ans

    [[ "$ans" =~ ^[Yy]$ ]] || exit 1
fi

# =====================================================
# Clone Helper
# =====================================================

clone_if_missing() {

    local url="$1"
    local branch="$2"
    local dir="$3"

    local args=()

    [ -n "$branch" ] && args+=(-b "$branch")
    [ -n "$DEPTH" ] && args+=(--depth "$DEPTH")

    if [ -d "$dir/.git" ]; then
        skip "$dir already exists"
        return 0
    fi

    [ -d "$dir" ] && rm -rf "$dir"

    local i
    local cloned=0

    for ((i=1;i<=RETRIES;i++)); do

        echo
        echo "[CLONE] $dir (attempt $i/$RETRIES)"

        if git clone "${args[@]}" "$url" "$dir"; then
            cloned=1
            break
        fi

        rm -rf "$dir"
        sleep 2

    done

    if [ "$cloned" -eq 1 ]; then
        success "$dir"
        return 0
    fi

    fail "$dir"
    return 1
}

# =====================================================
# Cherry Pick Helper
# =====================================================

apply_commit() {

    local repo="$1"
    local remote="$2"
    local commit="$3"

    (
        cd "$repo" || exit 1

        git fetch "$remote" "$commit" >/dev/null 2>&1 &&
        git cherry-pick FETCH_HEAD >/dev/null 2>&1
    )

    if [ $? -eq 0 ]; then
        success "$repo : ${commit:0:8}"
        return 0
    fi

    (
        cd "$repo" >/dev/null 2>&1 &&
        git cherry-pick --abort >/dev/null 2>&1 || true
    )

    fail "$repo : ${commit:0:8}"
    return 1
}

# =====================================================
# Device Trees
# =====================================================

clone_if_missing \
"https://github.com/k78168782/android_device_motorola_fogos.git" \
"pixelos" \
"device/motorola/fogos"

clone_if_missing \
"https://github.com/tiraq-official/android_device_motorola_sm6375-common.git" \
"17.0" \
"device/motorola/sm6375-common"

# =====================================================
# Vendor Trees
# =====================================================

clone_if_missing \
"https://github.com/tiraq-official/proprietary_vendor_motorola_fogos.git" \
"17.0" \
"vendor/motorola/fogos"

clone_if_missing \
"https://github.com/tiraq-official/proprietary_vendor_motorola_sm6375-common.git" \
"17.0" \
"vendor/motorola/sm6375-common"

# =====================================================
# Kernel
# =====================================================

clone_if_missing \
"https://github.com/k78168782/android_kernel_motorola_sm6375.git" \
"lineage-23.2" \
"kernel/motorola/sm6375"

# =====================================================
# Hardware
# =====================================================

clone_if_missing \
"https://github.com/tiraq-official/android_hardware_motorola.git" \
"lineage-23.2" \
"hardware/motorola"

clone_if_missing \
"https://github.com/tiraq-official/hardware_dolby_motorola.git" \
"main" \
"hardware/dolby"

clone_if_missing \
"https://github.com/tiraq-official/android_hardware_samsung_slsi_nfc.git" \
"" \
"hardware/samsung_slsi/nfc"

# =====================================================
# Apps
# =====================================================

clone_if_missing \
"https://github.com/tiraq-official/packages_apps_ViPER4AndroidFX.git" \
"v4a" \
"packages/apps/ViPER4AndroidFX"

clone_if_missing \
"https://github.com/tiraq-official/android_packages_apps_FogosParts.git" \
"main" \
"packages/apps/FogosParts"

# =====================================================
# Moto Camera
# =====================================================

echo
echo "[INSTALL] MotoCamera"

if curl -LSs \
https://raw.githubusercontent.com/fogos-5-4/vendor_motorola_motocam/fogos/install-motocamera.sh \
| bash; then

    success "MotoCamera installer"

else

    fail "MotoCamera installer"

fi

# =====================================================
# SePolicy Patch
# =====================================================

echo
echo "[PATCH] system/sepolicy"

apply_commit \
"system/sepolicy" \
"https://github.com/fogos-5-4/system_sepolicy.git" \
"e62b2dd8a6f7068d8eccb04d26f19eff55f0f944"

# =====================================================
# DeviceAsWebcam Patches
# =====================================================

echo
echo "[PATCH] DeviceAsWebcam"

(
cd packages/services/DeviceAsWebcam || exit 1

git remote remove fogos 2>/dev/null || true

git remote add fogos \
https://github.com/fogos-5-4/packages_services_DeviceAsWebcam.git \
2>/dev/null || true

git fetch fogos >/dev/null 2>&1
)

apply_commit \
"packages/services/DeviceAsWebcam" \
"https://github.com/fogos-5-4/packages_services_DeviceAsWebcam.git" \
"08fb6ea21b071e4aa9ac5341e34ab128c4c6c9c6"

apply_commit \
"packages/services/DeviceAsWebcam" \
"https://github.com/fogos-5-4/packages_services_DeviceAsWebcam.git" \
"498ac4b643275247161903a1ff711f2435fcf4ba"

apply_commit \
"packages/services/DeviceAsWebcam" \
"https://github.com/fogos-5-4/packages_services_DeviceAsWebcam.git" \
"d5f3b26641588a16af5dcefd87edd31286fb175d"

apply_commit \
"packages/services/DeviceAsWebcam" \
"https://github.com/fogos-5-4/packages_services_DeviceAsWebcam.git" \
"9b97d83ae9f274fc4800df6c7042cf1cab6f8c8e"

# =====================================================
# Final Report
# =====================================================

END_TIME=$(date +%s)
ELAPSED=$((END_TIME - START_TIME))

TOTAL=$(( ${#SUCCEEDED[@]} + ${#FAILED[@]} ))

if [ "$TOTAL" -gt 0 ]; then
    SUCCESS_RATE=$(( ${#SUCCEEDED[@]} * 100 / TOTAL ))
else
    SUCCESS_RATE=0
fi

echo
echo "=================================================="
echo "                 FOGOS REPORT"
echo "=================================================="

if [ ${#FAILED[@]} -eq 0 ]; then
    echo "Status : ✅ DONE"
else
    echo "Status : ❌ DONE WITH ERRORS"
fi

echo
echo "Elapsed Time : ${ELAPSED}s"
echo "Success Rate : ${SUCCESS_RATE}%"

echo
echo "Successful (${#SUCCEEDED[@]})"
echo "--------------------------------------------------"

for item in "${SUCCEEDED[@]}"; do
    echo "✅ $item"
done

echo

echo "Skipped (${#SKIPPED[@]})"
echo "--------------------------------------------------"

for item in "${SKIPPED[@]}"; do
    echo "⚠️  $item"
done

echo

echo "Failed (${#FAILED[@]})"
echo "--------------------------------------------------"

for item in "${FAILED[@]}"; do
    echo "❌ $item"
done

echo
echo "=================================================="

if [ ${#FAILED[@]} -gt 0 ]; then
    exit 1
fi

exit 0
