# Maintainer: mayloglog <maylog@qq.com>
# Build from this source checkout (offline-friendly, for testing):
#   makepkg -si
# For a release build, replace source=()/sha256sums=() with a tagged tarball:
#   source=("$pkgname-$pkgver.tar.gz::$url/archive/refs/tags/v$pkgver.tar.gz")
#   sha256sums=('SKIP')
pkgname=universal-boot-repair
pkgver=0.1.0
pkgrel=1
pkgdesc='Universal boot repair helper (Arch/Manjaro support first) with GUI partition picker'
arch=('any')
url='https://github.com/mayloglog/universal-boot-repair'
license=('custom')
depends=('bash' 'util-linux' 'parted')
optdepends=('yad: graphical partition picker (recommended)'
            'zenity: alternative GTK dialogs'
            'os-prober: detect Windows and other Linux installations'
            'grub: GRUB tools available in the Live environment')
source=()
sha256sums=()

package() {
    install -Dm755 "$startdir/boot-repair.sh" "$pkgdir/usr/bin/boot-repair"
    install -Dm755 "$startdir/lib/grub-common.sh" "$pkgdir/usr/share/boot-repair/lib/grub-common.sh"
    install -Dm755 "$startdir/lib/partition-ui.sh" "$pkgdir/usr/share/boot-repair/lib/partition-ui.sh"
    install -Dm644 "$startdir/README.md" "$pkgdir/usr/share/doc/$pkgname/README.md"
}
