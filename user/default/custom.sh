#!/bin/bash

set -e

echo "=============================================="
echo "Running custom commands"

# -------------------------------------------------
# Guard against upstream OpenWrt group-id collisions
#
# Upstream added package/system/hardware-support, whose subpackages
# (audio/video/accel/input/dvb/kvm/printer/scanner/hidraw-support) each
# declare USERID groups. The iStoreOS packages feed still ships
# sane-backends (group "scanner") and tvheadend (group "dvb"), so the
# duplicate group ids abort `make defconfig` with:
#   id of group <name> collides with that defined in .../hardware-support/Makefile
# None of the hardware-support subpackages are selected by our .config,
# so dropping their USERID declarations is safe and unblocks defconfig.
# -------------------------------------------------

if [ -f package/system/hardware-support/Makefile ]; then
    sed -i '/^[[:space:]]*USERID:=/d' package/system/hardware-support/Makefile
fi

# -------------------------------------------------
# Existing W1700K custom files
# -------------------------------------------------

mkdir -p feeds/luci/modules/luci-mod-status/patches

cp -f $DK_PROFILE/patches/998-single-wiphy.patch \
    feeds/luci/modules/luci-mod-status/patches/998-single-wiphy.patch

# -------------------------------------------------
# dnsmasq: do not let LuCI write a cache_rr type dnsmasq rejects
#
# luci-mod-network's DHCP/DNS page builds its "Cache RR" selector from
# recordtypes[] in view/network/dns.js, and that array contains 'ALIAS'.
# dnsmasq 2.93 answers "bad RR type" for it and refuses to start, so merely
# saving that page writes a config that kills DHCP and DNS for the whole LAN:
# clients that already hold a lease keep working while anything connecting
# afterwards is stuck at "obtaining IP address" - which looks like a Wi-Fi
# fault but is not.
#
# Best effort and deliberately non-fatal: the S18 w1700k-dnsmasq-guard init
# script repairs an already-written config on the device, so a moved or
# reformatted feed file only costs the UI-side prevention.
LUCI_DNS_JS=feeds/luci/modules/luci-mod-network/htdocs/luci-static/resources/view/network/dns.js
if [ -f "$LUCI_DNS_JS" ]; then
    if grep -q "'ALIAS'" "$LUCI_DNS_JS"; then
        sed -i "s/'ALIAS',//" "$LUCI_DNS_JS"
        if grep -q "'ALIAS'" "$LUCI_DNS_JS"; then
            echo "::warning::could not strip 'ALIAS' from $LUCI_DNS_JS"
        else
            echo "luci-mod-network: dropped 'ALIAS' from the DNS RR type list"
        fi
    else
        echo "luci-mod-network: no 'ALIAS' RR type present (already fixed upstream?)"
    fi
else
    echo "::warning::$LUCI_DNS_JS not found; skipped the ALIAS fix"
fi

if [ ! -d package/luci-app-wifi7 ]; then
    echo "ERROR: luci-app-wifi7 missing" >&2
    exit 1
fi
if [ ! -f $DK_PROFILE/patches/998-wifi7-i18n.patch ]; then
    echo "ERROR: 998-wifi7-i18n.patch missing" >&2
    exit 1
fi
patch -d package/luci-app-wifi7 -p1 --ignore-whitespace < $DK_PROFILE/patches/998-wifi7-i18n.patch

if [ ! -d package/luci-app-w1700k-fancontrol ]; then
    echo "ERROR: luci-app-w1700k-fancontrol missing" >&2
    exit 1
fi
if [ ! -f $DK_PROFILE/patches/998-fancontrol-i18n.patch ]; then
    echo "ERROR: 998-fancontrol-i18n.patch missing" >&2
    exit 1
fi
patch -d package/luci-app-w1700k-fancontrol -p1 --ignore-whitespace < $DK_PROFILE/patches/998-fancontrol-i18n.patch

if [ ! -d package/luci-app-airoha-npu ]; then
    echo "ERROR: luci-app-airoha-npu missing" >&2
    exit 1
fi
if [ ! -f $DK_PROFILE/patches/998-npu-i18n.patch ]; then
    echo "ERROR: 998-npu-i18n.patch missing" >&2
    exit 1
fi
patch -d package/luci-app-airoha-npu -p1 --ignore-whitespace < $DK_PROFILE/patches/998-npu-i18n.patch

if [ ! -d package/luci-app-airoha-flowsense ]; then
    echo "ERROR: luci-app-airoha-flowsense missing" >&2
    exit 1
fi
if [ ! -f $DK_PROFILE/patches/998-flowsense-i18n.patch ]; then
    echo "ERROR: 998-flowsense-i18n.patch missing" >&2
    exit 1
fi
patch -d package/luci-app-airoha-flowsense -p1 --ignore-whitespace < $DK_PROFILE/patches/998-flowsense-i18n.patch


# -------------------------------------------------
# Install latest Aurora LuCI theme
# -------------------------------------------------

echo "Installing latest Aurora LuCI theme..."

rm -rf package/luci-theme-aurora

if ! git clone \
    --depth=1 \
    https://github.com/eamonxg/luci-theme-aurora.git \
    package/luci-theme-aurora
then
    echo "ERROR: Failed to download Aurora theme!"
    exit 1
fi

if [ ! -f package/luci-theme-aurora/Makefile ]; then
    echo "ERROR: Aurora theme was downloaded, but Makefile is missing!"
    exit 1
fi

echo "Aurora theme installed successfully."


# -------------------------------------------------
# Install Aurora theme configuration app
# -------------------------------------------------

echo "Installing Aurora theme configuration app..."

rm -rf package/luci-app-aurora-config

if ! git clone \
    --depth=1 \
    https://github.com/eamonxg/luci-app-aurora-config.git \
    package/luci-app-aurora-config
then
    echo "ERROR: Failed to download Aurora theme configuration app!"
    exit 1
fi

if [ ! -f package/luci-app-aurora-config/Makefile ]; then
    echo "ERROR: Aurora theme configuration app was downloaded, but Makefile is missing!"
    exit 1
fi

echo "Aurora theme configuration app installed successfully."

# 修改 Aurora 菜单式样（默认侧边栏 + 小圆角）
TPL_DIR="package/luci-app-aurora-config/root/usr/share/aurora/"
if ls "$TPL_DIR"/*.template >/dev/null 2>&1; then
    sed -i "s/nav_type '.*'/nav_type 'sidebar'/g; s/struct_radius_base '.*'/struct_radius_base '0.125rem'/g" "$TPL_DIR"/*.template
    if grep -q "nav_type 'sidebar'" "$TPL_DIR"/*.template; then
        echo "theme-aurora nav preset applied!"
    else
        echo "theme-aurora nav preset failed; continuing!"
    fi
else
    echo "theme-aurora nav preset skipped (no templates); continuing!"
fi


# -------------------------------------------------
# Add Chinese translations for Airoha LuCI apps
# -------------------------------------------------

echo "Installing Chinese translations for Airoha LuCI apps..."

translation_targets=(
    "luci-app-airoha-flowsense|package/luci-app-airoha-flowsense"
    "luci-app-airoha-npu|package/luci-app-airoha-npu"
    "luci-app-w1700k-fancontrol|package/luci-app-w1700k-fancontrol"
    "luci-app-wifi7|package/luci-app-wifi7"
)

for translation_target in "${translation_targets[@]}"; do
    package_name="${translation_target%%|*}"
    target="${translation_target#*|}"
    translation="$DK_PROFILE/po/zh_Hans/${package_name}.po"

    if [ ! -d "$target" ]; then
        echo "ERROR: Translation target package is missing: $target"
        exit 1
    fi
    if [ ! -f "$translation" ]; then
        echo "ERROR: Translation file is missing: $translation"
        exit 1
    fi

    mkdir -p "$target/po/zh_Hans"
    cp -f "$translation" "$target/po/zh_Hans/${package_name}.po"
done

# The temperature & fan overview widget ships as 15_temperature.js inside
# luci-mod-status. Core modules translate via luci-base's "base" domain, so
# append its strings to the upstream base.po for the Chinese UI.
BASE_PO="feeds/luci/modules/luci-base/po/zh_Hans/base.po"
if [ -f "$BASE_PO" ] && [ -f $DK_PROFILE/po/zh_Hans/base-custom.po ]; then
    cat $DK_PROFILE/po/zh_Hans/base-custom.po >> "$BASE_PO"
fi

# The upstream menu titles omit the vendor prefix. Keep the user-facing
# application names explicit without changing application behavior.
if [ -f package/luci-app-airoha-npu/root/usr/share/luci/menu.d/luci-app-airoha-npu.json ]; then
    sed -i 's/"title": "SoC Status"/"title": "Airoha SoC 状态"/' \
        package/luci-app-airoha-npu/root/usr/share/luci/menu.d/luci-app-airoha-npu.json
fi
if [ -d package/luci-app-airoha-flowsense ]; then
    find package/luci-app-airoha-flowsense -type f \( -name '*.json' -o -name '*.js' \) -exec \
        sed -i -e 's/"title": "FlowSense"/"title": "Airoha 流量感知"/g' \
               -e 's/"title": "Airoha FlowSense"/"title": "Airoha 流量感知"/g' {} +
fi

# Move Airoha Fan Control from the System menu into the Status menu, between
# Airoha SoC Status (npu) and Airoha FlowSense. The dispatcher types menu
# order as int, so use consecutive integers: npu 15, fan 16, flowsense 17.
if [ -f package/luci-app-w1700k-fancontrol/root/usr/share/luci/menu.d/luci-app-w1700k-fancontrol.json ]; then
    sed -i -e 's#admin/system/fan#admin/status/fan#g' \
           -e 's#"order": 90#"order": 16#' \
        package/luci-app-w1700k-fancontrol/root/usr/share/luci/menu.d/luci-app-w1700k-fancontrol.json
fi
if [ -f package/luci-app-airoha-flowsense/root/usr/share/luci/menu.d/luci-app-airoha-flowsense.json ]; then
    sed -i 's#"order": 16#"order": 17#' \
        package/luci-app-airoha-flowsense/root/usr/share/luci/menu.d/luci-app-airoha-flowsense.json
fi

echo "Airoha LuCI translations installed successfully."

# The package index is generated during feeds install, before these
# translation files existed. Drop the cached index so make defconfig
# rescans and registers the new luci-i18n-*-zh-cn packages.
rm -rf tmp/info 2>/dev/null || true
rm -f tmp/.packageinfo 2>/dev/null || true


# -------------------------------------------------
# Wireless regdb power boost (quilt-applied, after fork 555)
# 556 CN 2.4G/5.2G + US 5.2G/5.5G to 30dBm
# -------------------------------------------------
mkdir -p package/firmware/wireless-regdb/patches

if [ -f "$DK_PROFILE/patches/610-w1700k-cn-us-power-30.patch" ]; then
    cp -f "$DK_PROFILE/patches/610-w1700k-cn-us-power-30.patch" package/firmware/wireless-regdb/patches/
    echo "regdb patch: 610-w1700k-cn-us-power-30.patch"
else
    echo "ERROR: regdb patch missing: 610-w1700k-cn-us-power-30.patch" >&2
    exit 1
fi

# -------------------------------------------------
# usteer: check pcap return values (GCC 15 build fix)
#
# libpcap declares pcap_compile/pcap_setfilter/pcap_loop with
# __attribute__((warn_unused_result)) and usteer's own CMakeLists.txt adds
# -Wall -Werror, so the feed package fails to compile on the GCC 15 toolchain:
#
#   monitor.c:193:9: error: ignoring return value of 'pcap_compile' ...
#                      [-Werror=unused-result]
#
# usteer is selected in config.diff (usteer=y, via luci-app-usteer), so the
# whole build fails until this applies. Dropped into the feed package's
# patches/ directory, which is where quilt looks for it.
# -------------------------------------------------
USTEER_PKG=package/feeds/packages/usteer
if [ -d "$USTEER_PKG" ]; then
    mkdir -p "$USTEER_PKG/patches"
    if [ -f "$DK_PROFILE/patches/901-usteer-check-pcap-return-values.patch" ]; then
        cp -f "$DK_PROFILE/patches/901-usteer-check-pcap-return-values.patch" "$USTEER_PKG/patches/"
        echo "usteer patch: 901-usteer-check-pcap-return-values.patch"
    else
        echo "ERROR: usteer patch missing: 901-usteer-check-pcap-return-values.patch" >&2
        exit 1
    fi
else
    echo "ERROR: $USTEER_PKG not found; the packages feed did not install usteer" >&2
    exit 1
fi


# -------------------------------------------------
# iwinfo: upstream PKG_MIRROR_HASH does not match its own tarball
#
# At 4e8f96b7d7 upstream bumped libiwinfo to 2026-12-08 (1bf55667) and wrote
# PKG_MIRROR_HASH 5f263e16d3e4...  The tarball generated during the build
# hashes to fac1b06b7ce8..., so download.pl aborts and the world build stops:
#
#   Hash mismatch for file libiwinfo-2026.12.08~1bf55667.tar.zst
#
# The source is fine - the pinned commit checks out and packs correctly - so
# the stale expectation is the defect. Dropping the line makes the package use
# PKG_SOURCE_VERSION (unchanged) as the only reference. Remove this once
# upstream records a hash that matches what it produces.
# -------------------------------------------------
IWINFO_MK=package/network/utils/iwinfo/Makefile
if [ -f "$IWINFO_MK" ]; then
    if grep -q '^PKG_MIRROR_HASH:=5f263e16d3e4' "$IWINFO_MK"; then
        sed -i '/^PKG_MIRROR_HASH:=5f263e16d3e4/d' "$IWINFO_MK"
        echo "iwinfo: dropped stale PKG_MIRROR_HASH (upstream hash does not match its own tarball)"
    else
        echo "iwinfo: no stale PKG_MIRROR_HASH present (upstream may have fixed it)"
    fi
else
    echo "ERROR: $IWINFO_MK not found" >&2
    exit 1
fi


# -------------------------------------------------
# Transparent proxy: nikki + mihomo (Clash.Meta)
#
# OpenClash and the eBPF-based honk proxy were both removed from this
# profile. The replacement is mihomo (the Clash.Meta core) driven by
# nikki, both coming from the nikkinikki-org/OpenWrt-nikki feed that
# user/default/feeds.conf adds *before* scripts/feeds update/install
# runs (adding it here in custom.sh would be too late - the feed is
# already installed by this point, which is exactly why OpenClash and
# honk had to be cloned into package/ instead).
#
# Nothing to do here: the packages are selected in user/*/config.diff.
# -------------------------------------------------


# -------------------------------------------------
# Install iStore app store (luci-app-store)
#
# 注意：iStore 官方推荐用 feeds 方式接入（改 feeds.conf.default 后
# feeds update/install），但本项目 CI 在跑 custom.sh 之前就已经执行完
# feeds update -a 与 feeds install -a，此时再加 feed 不会生效。
# 因此这里沿用项目既有的 package/ 克隆方式（与 Aurora 主题一致）。
# iStore 的 Makefile 通过 include $(TOPDIR)/feeds/luci/luci.mk 引用 LuCI，
# 该文件在 feeds install -a 之后已存在，故克隆到 package/ 下可正常编译。
#
# iStore 的 Makefile 用 USE_APK="$(CONFIG_USE_APK)" 判断包管理器，
# 本固件 CONFIG_USE_APK=y，会自动安装 apk 分支（含 apk 商店源与签名公钥）。
# -------------------------------------------------

echo "Installing iStore app store..."

rm -rf /tmp/istore-src \
       package/luci-app-store package/luci-lib-taskd \
       package/luci-lib-xterm package/taskd

if ! git clone \
    --depth=1 \
    https://github.com/linkease/istore.git \
    /tmp/istore-src
then
    echo "ERROR: Failed to download iStore!"
    exit 1
fi

# iStore 仓库把 4 个包都放在 luci/ 目录下，需一并取出
cp -r /tmp/istore-src/luci/luci-app-store package/luci-app-store
cp -r /tmp/istore-src/luci/luci-lib-taskd package/luci-lib-taskd
cp -r /tmp/istore-src/luci/luci-lib-xterm package/luci-lib-xterm
cp -r /tmp/istore-src/luci/taskd          package/taskd
rm -rf /tmp/istore-src

for istore_pkg in luci-app-store luci-lib-taskd luci-lib-xterm taskd; do
    if [ ! -f "package/$istore_pkg/Makefile" ]; then
        echo "ERROR: iStore package $istore_pkg Makefile is missing!"
        exit 1
    fi
done

echo "iStore installed successfully."

# Set the store sidebar title to Chinese directly. The upstream controller uses
# entry({...}, call("redirect_index"), _("iStore"), 31); patching that one string
# avoids relying on luci.mk i18n package generation, which is fragile when the
# package is vendored into package/ (it can drop the main package symbol).
if [ -f "package/luci-app-store/luasrc/controller/store.lua" ]; then
    sed -i 's/_("iStore")/"应用商店"/g' package/luci-app-store/luasrc/controller/store.lua
else
    echo "WARNING: store controller not found; store menu title will stay English."
fi

# 重新扫描包索引，确保 make defconfig 能识别新加入的包
rm -rf tmp/info 2>/dev/null || true
rm -f tmp/.packageinfo 2>/dev/null || true


# -------------------------------------------------
# Install iStoreOS in-tree packages (istoreos-25.12)
#
# Clones istoreos/istoreos at the pinned istoreos-25.12 branch and copies
# its iStoreOS-specific in-tree packages into package/:
#   package/istoreos-files  - core iStoreOS files: Argon-based UI defaults +
#                             easepi icons, blockmount auto-mount, fstab LuCI
#                             menu, first-boot uci-defaults (09_istoreos /
#                             99_theme ...)
#   package/diy/dkml        - dynamic kernel module loader/unloader
#   package/diy/luci-app-ota- LuCI OTA firmware flashing app
#
# The wider iStoreOS package ecosystem (jjm2473 packages/luci forks and the
# openwrt-third feed with luci-theme-argon) is pulled in via
# user/default/feeds.conf during `scripts/feeds update/install`, which runs
# before this script.
# -------------------------------------------------

echo "Installing iStoreOS packages..."

rm -rf /tmp/istoreos-src package/istoreos-files package/diy

if ! git clone \
    --depth=1 \
    --branch istoreos-25.12 \
    https://github.com/istoreos/istoreos.git \
    /tmp/istoreos-src
then
    echo "ERROR: Failed to download iStoreOS!"
    exit 1
fi

cp -r /tmp/istoreos-src/package/istoreos-files package/istoreos-files
mkdir -p package/diy
cp -r /tmp/istoreos-src/package/diy/dkml package/diy/dkml
cp -r /tmp/istoreos-src/package/diy/luci-app-ota package/diy/luci-app-ota
rm -rf /tmp/istoreos-src

for istoreos_pkg in istoreos-files diy/dkml diy/luci-app-ota; do
    if [ ! -f "package/$istoreos_pkg/Makefile" ]; then
        echo "ERROR: iStoreOS package $istoreos_pkg Makefile is missing!"
        exit 1
    fi
done

echo "iStoreOS packages installed successfully."

# 重新扫描包索引，确保 make defconfig 能识别新加入的包
rm -rf tmp/info 2>/dev/null || true
rm -f tmp/.packageinfo 2>/dev/null || true


# -------------------------------------------------
# honk was removed
#
# honk was an eBPF transparent proxy vendored from daeuniverse/honk as a
# prebuilt aarch64-musl binary, packaged in user/default/honk. It was
# dropped together with OpenClash in favour of nikki + mihomo (see the
# transparent-proxy section above). The kernel capabilities it needed
# (DEBUG_INFO / BTF / cgroup-bpf / netns / sched-bpf / nft-queue) were
# removed from user/*/config.diff as well, so the eBPF kmods and the
# BTF-enabled kernel are no longer part of the image.
# -------------------------------------------------


# -------------------------------------------------
# Enable Chinese language
# -------------------------------------------------

echo "Enabling Chinese language..."

grep -qxF 'CONFIG_LUCI_LANG_zh_Hans=y' .config || \
    echo 'CONFIG_LUCI_LANG_zh_Hans=y' >> .config


# -------------------------------------------------
# Enable Aurora
# -------------------------------------------------

echo "Enabling Aurora theme..."

grep -qxF 'CONFIG_PACKAGE_luci-theme-aurora=y' .config || \
    echo 'CONFIG_PACKAGE_luci-theme-aurora=y' >> .config

grep -qxF 'CONFIG_PACKAGE_luci-app-aurora-config=y' .config || \
    echo 'CONFIG_PACKAGE_luci-app-aurora-config=y' >> .config


echo "=============================================="
echo "Custom commands completed"
