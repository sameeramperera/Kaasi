#!/usr/bin/env sh
# Release APK with the browser version inside, served from the phone (no CDN).
set -eu
cd "$(dirname "$0")/.."

# Otherwise the web build would include the previous tar.
rm -f assets/web/kasi_web.tar

flutter build web --release --no-web-resources-cdn --pwa-strategy=none --no-source-maps --no-wasm-dry-run
python3 - <<'PY'
import os, tarfile
root = 'build/web'
# Only the CanvasKit build the page loads; skips ~30 MB.
def wanted(rel):
    if rel.endswith('.symbols'):
        return False
    if rel.startswith('canvaskit/'):
        return rel in ('canvaskit/canvaskit.js', 'canvaskit/canvaskit.wasm')
    return True
with tarfile.open('assets/web/kasi_web.tar', 'w', format=tarfile.USTAR_FORMAT) as t:
    for d, _, files in os.walk(root):
        for f in sorted(files):
            full = os.path.join(d, f)
            rel = os.path.relpath(full, root)
            if wanted(rel):
                t.add(full, arcname=rel)
print('browser version:', os.path.getsize('assets/web/kasi_web.tar') // 1024, 'KB')
PY

flutter build apk --release "$@"

# Release files, named as on GitHub: only from a build signed with the release key.
if [ ! -f android/key.properties ]; then
  echo "No android/key.properties: signed with the debug key, so no release files."
  exit 0
fi
version=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
apk="kasi-v$version.apk"
cp build/app/outputs/flutter-apk/app-release.apk "build/$apk"
(cd build && sha256sum "$apk" > "$apk.sha256")
echo "release files: build/$apk and build/$apk.sha256"
