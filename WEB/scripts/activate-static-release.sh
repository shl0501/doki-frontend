#!/usr/bin/env bash
# Ubuntu 정적 웹 전용. backend / nginx 설정 / 서비스 재시작은 하지 않는다.
# ssh ... 'sudo bash -s -- RELEASE /tmp/ARCHIVE.tar.gz' < scripts/activate-static-release.sh
set -euo pipefail

release="${1:?release name required}"
archive="${2:?archive path required}"
base=/var/www/dokilabs-web

[[ "$release" =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]+$ ]] || { echo 'Invalid release name' >&2; exit 1; }
[[ "$archive" =~ ^/tmp/[a-zA-Z0-9][a-zA-Z0-9._-]*\.tar\.gz$ && -f "$archive" ]] || { echo 'Invalid archive' >&2; exit 1; }
[[ -L "$base/current" && -r "$base/current/config.json" ]] || { echo 'Current config is required' >&2; exit 1; }
destination="$base/releases/$release"
[[ ! -e "$destination" ]] || { echo 'Release already exists' >&2; exit 1; }

# Only accept our build archive's relative paths, never extraction outside this release.
if tar -tzf "$archive" | grep -Eq '(^/|(^|/)\.\.(/|$))'; then
  echo 'Unsafe archive path' >&2
  exit 1
fi
mkdir "$destination"
tar --no-same-owner -xzf "$archive" -C "$destination"
[[ -s "$destination/index.html" && -d "$destination/assets" ]]
cp "$base/current/config.json" "$destination/config.json"

# 이전 탭의 main.js는 이전 lazy JS/CSS 파일명을 계속 참조한다.
# hash가 붙은 assets만 보존하고 index.html/config.json/media는 새 버전을 사용한다.
# --ignore-existing: 새 빌드의 파일은 절대 덮어쓰지 않는다. --delete 금지.
for previous in "$base"/releases/*; do
  [[ "$previous" != "$destination" && -d "$previous/assets" ]] || continue
  rsync -a --ignore-existing "$previous/assets/" "$destination/assets/"
done
chown -R www-data:www-data "$destination"
find "$destination" -type d -exec chmod 755 {} +
find "$destination" -type f -exec chmod 644 {} +
nginx -t

# 같은 파일시스템에서 symlink를 원자적으로 교체한다. 기존 릴리스는 롤백용으로 남긴다.
link="$base/.current-$release"
[[ ! -e "$link" && ! -L "$link" ]]
ln -s "$destination" "$link"
mv -Tf "$link" "$base/current"
echo "Activated: $release (previous hashed assets retained)"
