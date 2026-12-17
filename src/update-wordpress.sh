#! @bash@/bin/bash

export PATH=/empty:@path@
set -e

usage() {
  cat <<EOF
Usage: $0 [OPTIONS] [WPDIR]

Options:
  -s, --src DIR     Path to the source WordPress files (default: @wordpress-source@/share/wordpress)
  -h, --help        Show this help message and exit
EOF
}

if ! OPTS=$(getopt -o s:w:h --long src:,wp:,help -n 'parse-options' -- "$@"); then
  usage >&2
  exit 1
fi

eval set -- "$OPTS"

SRCDIR=""
WPDIR=""

while true; do
  case "$1" in
    -s|--src)
      SRCDIR="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [ -z "$SRCDIR" ]; then
  SRCDIR="@wordpress-source@/share/wordpress"
fi

if [ $# -gt 0 ]; then
  WPDIR="$1"
fi

if [ -z "$WPDIR" ]; then
  WPDIR="$(pwd)"
fi

cd "$WPDIR" || exit 1

if [ ! -f "wp-config.php" ] && [ ! -f "wp-config-sample.php" ]; then
  echo "Error: '$WPDIR' does not contain a WordPress installation." >&2
  exit 1
fi

echo "Updating WordPress installation in $WPDIR using source from $SRCDIR"

TMPDIR=$(mktemp -d)
# A copy of all of WordPress, which would otherwise pile up, one per run
trap 'rm -rf "$TMPDIR"' EXIT

cp -r "$SRCDIR"/wp-includes "$SRCDIR"/wp-admin "$SRCDIR"/wp-content "$SRCDIR"/*.* "$TMPDIR"
chmod ug+w -R "$TMPDIR"

# WordPress is in maintenance mode only while $upgrading is under 10
# minutes old. noclobber makes this fail if another update is running.
if ! (set -o noclobber; echo "<?php \$upgrading = $(date +%s); ?>" > .maintenance); then
  echo "Error: $WPDIR/.maintenance exists, so another update may be running." \
    "If none is, remove it and try again." >&2
  exit 1
fi
rm -rf wp-includes wp-admin

cp -r "$TMPDIR"/* .

rm .maintenance
