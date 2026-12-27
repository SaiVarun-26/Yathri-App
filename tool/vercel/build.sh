#!/usr/bin/env bash
# Builds the Government portal on Vercel, which has no Flutter of its own.
# vercel.json runs this. The result is in build/web.
set -euo pipefail

# Keep in step with the version the project is developed with.
version=3.47.5

sdk="${TMPDIR:-/tmp}/flutter-$version"
[ -d "$sdk" ] || git clone --quiet --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$sdk"
export PATH="$sdk/bin:$PATH"
flutter config --no-analytics
flutter --version

# The header says Staging on every preview, so that only the production site
# can be taken for the real one.
defines=()
[ "${VERCEL_ENV:-}" != preview ] || defines+=(--dart-define=YATHRI_ENVIRONMENT=staging)
# Set this in Vercel's project settings to use another map tile provider.
[ -z "${YATHRI_TILE_URL:-}" ] || defines+=("--dart-define=YATHRI_TILE_URL=$YATHRI_TILE_URL")

flutter build web --release --target lib/admin_main.dart "${defines[@]}"
