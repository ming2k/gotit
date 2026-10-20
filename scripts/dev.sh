#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

info() {
    echo "[INFO] $*"
}

err() {
    echo "[ERROR] $*" >&2
}

cmd_check() {
    info "Running flutter analyze..."
    cd "${PROJECT_ROOT}"
    flutter analyze
    info "Running flutter test..."
    flutter test
    info "All checks passed!"
}

cmd_test() {
    info "Running test suite..."
    cd "${PROJECT_ROOT}"
    flutter test "$@"
}

cmd_run() {
    info "Launching GotIt..."
    cd "${PROJECT_ROOT}"
    flutter run "$@"
}

cmd_devtools() {
    info "Starting Flutter DevTools..."
    flutter pub global run devtools
}

cmd_build_apk() {
    info "Building Android release APK..."
    cd "${PROJECT_ROOT}"
    flutter build apk --release
    info "Build finished: build/app/outputs/flutter-apk/app-release.apk"
}

cmd_clean() {
    info "Cleaning build artifacts..."
    cd "${PROJECT_ROOT}"
    flutter clean
    flutter pub get
    info "Clean complete."
}

usage() {
    cat <<EOF
Usage: ./scripts/dev.sh <command> [args...]

Commands:
  run [args...]     Launch app with interactive hot-reload (r/R)
  test [args...]    Run automated unit and widget tests
  check             Run linter (analyze) and test suite
  build-apk         Build Android release APK
  devtools          Launch Flutter DevTools browser suite
  clean             Clean build cache and re-fetch packages
  help              Show this help message

Interactive keys while 'run' is active:
  r                 Hot reload (instant UI update)
  R                 Hot restart (restarts state & services)
  p                 Toggle debug visual layout paint
  q                 Quit application
EOF
}

case "${1:-help}" in
    run)
        shift
        cmd_run "$@"
        ;;
    test)
        shift
        cmd_test "$@"
        ;;
    check)
        cmd_check
        ;;
    build-apk)
        cmd_build_apk
        ;;
    devtools)
        cmd_devtools
        ;;
    clean)
        cmd_clean
        ;;
    help|--help|-h)
        usage
        ;;
    *)
        err "Unknown command: $1"
        usage
        exit 1
        ;;
esac
