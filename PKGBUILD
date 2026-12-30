# Maintainer: mayloglog <maylog@qq.com>
# Build from this source checkout (offline-friendly, for testing):
#   ./build.sh                 # or: makepkg -si
# For a release build, replace source=()/sha256sums=() with a tagged tarball:
#   source=("$pkgname-$pkgver.tar.gz::$url/archive/refs/tags/v$pkgver.tar.gz")
#   sha256sums=('SKIP')
pkgname=universal-boot-repair
pkgver=0.1.0
pkgrel=5
pkgdesc='Universal boot repair helper with localized GUI partition picker (Arch and Ubuntu/Debian support)'
arch=('any')
url='https://github.com/mayloglog/universal-boot-repair'
license=('custom')
depends=('bash' 'util-linux' 'parted' 'yad' 'os-prober' 'grub')
optdepends=('zenity: alternative GTK dialogs'
            'dosfstools: FAT32 ESP maintenance'
            'gdisk: GPT disk utilities')
source=()
sha256sums=()

package() {
    install -Dm755 "$startdir/boot-repair.sh" "$pkgdir/usr/bin/boot-repair"
    install -Dm755 "$startdir/lib/grub-common.sh" "$pkgdir/usr/share/boot-repair/lib/grub-common.sh"
    install -Dm755 "$startdir/lib/distro.sh" "$pkgdir/usr/share/boot-repair/lib/distro.sh"
    install -Dm755 "$startdir/lib/partition-ui.sh" "$pkgdir/usr/share/boot-repair/lib/partition-ui.sh"
    install -Dm755 "$startdir/lib/i18n.sh" "$pkgdir/usr/share/boot-repair/lib/i18n.sh"
    install -Dm755 "$startdir/lib/ui-dialogs.sh" "$pkgdir/usr/share/boot-repair/lib/ui-dialogs.sh"
    for _loc in en zh_CN zh_TW; do
        install -Dm644 "$startdir/lib/locale/${_loc}.sh" \
            "$pkgdir/usr/share/boot-repair/lib/locale/${_loc}.sh"
    done
    install -Dm644 "$startdir/README.md" "$pkgdir/usr/share/doc/$pkgname/README.md"
    install -Dm644 "$startdir/docs/PITFALLS.zh-CN.md" \
        "$pkgdir/usr/share/doc/$pkgname/PITFALLS.zh-CN.md"
}
