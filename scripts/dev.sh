#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="${ROOT_DIR}/PureMac.xcodeproj"
SCHEME="PureMac"
CONFIG="Debug"
DERIVED_DATA="${DERIVED_DATA:-/tmp/puremac-derived}"
APP_PATH="${DERIVED_DATA}/Build/Products/${CONFIG}/PureMac.app"
BUILD_LOG="${BUILD_LOG:-/tmp/puremac-dev-build.log}"
TEST_LOG="${TEST_LOG:-/tmp/puremac-dev-test.log}"
BUNDLE_ID="${BUNDLE_ID:-com.puremac.app}"

usage() {
  cat <<'EOF'
PureMac 本地调试脚本

用法:
  ./scripts/dev.sh [命令] [参数]

命令:
  run             增量编译 Debug 并重启 PureMac（默认）
  build           仅编译 Debug，不启动应用
  test [过滤条件]  运行 PureMacTests（例如: ./scripts/dev.sh test UpdateServiceTests）
  stop            关闭正在运行的 PureMac
  log             实时查看 PureMac 统一日志 (unified log)
  gen             通过 xcodegen 重新生成 PureMac.xcodeproj
  clean           清理 /tmp 下的 DerivedData 缓存与日志
  help            显示此帮助信息

环境变量:
  DERIVED_DATA    自定义构建产物目录（默认: /tmp/puremac-derived）
  BUNDLE_ID       日志过滤使用的 Bundle ID（默认: com.puremac.app）
EOF
}

build_debug() {
  echo "▸ Building ${SCHEME} (${CONFIG})..."
  if ! xcodebuild \
    -project "${PROJECT}" \
    -scheme "${SCHEME}" \
    -configuration "${CONFIG}" \
    -derivedDataPath "${DERIVED_DATA}" \
    CODE_SIGNING_ALLOWED=NO \
    build > "${BUILD_LOG}" 2>&1; then
    echo "✗ Build failed. Errors:"
    grep -E "error:" "${BUILD_LOG}" | head -n 30 || tail -n 30 "${BUILD_LOG}"
    echo "  Full log: ${BUILD_LOG}"
    exit 1
  fi
  echo "✓ Build succeeded: ${APP_PATH}"
}

stop_app() {
  if pgrep -x "PureMac" >/dev/null 2>&1; then
    echo "▸ Stopping running PureMac..."
    pkill -x "PureMac" || true
    for _ in {1..10}; do
      pgrep -x "PureMac" >/dev/null 2>&1 || break
      sleep 0.2
    done
  fi
}

cmd="${1:-run}"
shift || true

case "${cmd}" in
  run)
    build_debug
    stop_app
    echo "▸ Launching PureMac..."
    open -n "${APP_PATH}"
    ;;
  build)
    build_debug
    ;;
  test)
    extra_args=()
    if [[ -n "${1:-}" ]]; then
      filter="$1"
      if [[ "${filter}" == PureMacTests/* ]]; then
        extra_args+=("-only-testing:${filter}")
      else
        extra_args+=("-only-testing:PureMacTests/${filter}")
      fi
      echo "▸ Running tests: ${extra_args[0]}"
    else
      echo "▸ Running all PureMacTests..."
    fi
    if ! xcodebuild \
      -project "${PROJECT}" \
      -scheme "${SCHEME}" \
      -configuration "${CONFIG}" \
      -derivedDataPath "${DERIVED_DATA}" \
      CODE_SIGNING_ALLOWED=NO \
      "${extra_args[@]}" \
      test > "${TEST_LOG}" 2>&1; then
      echo "✗ Tests failed:"
      grep -E "error:|failed|Test Case.*failed" "${TEST_LOG}" | head -n 30 || tail -n 30 "${TEST_LOG}"
      echo "  Full log: ${TEST_LOG}"
      exit 1
    fi
    grep -E "Executed [0-9]+ test" "${TEST_LOG}" | tail -n 3 || true
    echo "✓ Tests succeeded."
    ;;
  stop)
    stop_app
    echo "✓ PureMac stopped."
    ;;
  log)
    echo "▸ Streaming unified logs for subsystem=${BUNDLE_ID} (Ctrl+C to stop)..."
    exec log stream --level debug --style compact --predicate "subsystem == \"${BUNDLE_ID}\""
    ;;
  gen)
    if ! command -v xcodegen >/dev/null 2>&1; then
      echo "✗ xcodegen 未安装，请先执行: brew install xcodegen"
      exit 1
    fi
    echo "▸ Generating Xcode project..."
    (cd "${ROOT_DIR}" && xcodegen generate)
    echo "✓ Done."
    ;;
  clean)
    echo "▸ Cleaning ${DERIVED_DATA} and logs..."
    rm -rf "${DERIVED_DATA}" "${BUILD_LOG}" "${TEST_LOG}"
    echo "✓ Cleaned."
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    echo "✗ Unknown command: ${cmd}"
    echo ""
    usage
    exit 1
    ;;
esac
