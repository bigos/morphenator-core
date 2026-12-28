#!/usr/bin/env sh
set -u

ROOT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
LISP_BIN="${LISP_BIN:-sbcl}"

SYSTEMS="morphenator-core basic-morphenator demo-morphenator basic-editor-morph"
FAIL_FAST=0
LIST_ONLY=0
SELECTED=""

usage() {
  cat <<'EOF'
Usage: ./run-all-tests.sh [options]

Options:
  --only <sys>   Run only one system (morphenator-core, basic-morphenator,
                 demo-morphenator, or basic-editor-morph)
  --fail-fast    Stop at the first failing test suite
  --list         Print the test systems and exit
  -h, --help     Show this help
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --only)
      shift
      [ "$#" -gt 0 ] || { echo "Missing argument for --only" >&2; exit 2; }
      SELECTED="$1"
      ;;
    --fail-fast)
      FAIL_FAST=1
      ;;
    --list)
      LIST_ONLY=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if [ -n "$SELECTED" ]; then
  case " $SYSTEMS " in
    *" $SELECTED "*) SYSTEMS="$SELECTED" ;;
    *)
      echo "Unknown system: $SELECTED" >&2
      exit 2
      ;;
  esac
fi

if [ "$LIST_ONLY" -eq 1 ]; then
  for sys in $SYSTEMS; do
    printf '%s/tests\n' "$sys"
  done
  exit 0
fi

run_one_system() {
  sys="$1"
  sys_dir="$ROOT_DIR/$sys"
  test_sys="$sys/tests"

  printf '\n=== Testing %s (%s) ===\n' "$test_sys" "$sys_dir"

  "$LISP_BIN" --noinform --non-interactive \
    --eval '(require :asdf)' \
    --eval "(push #P\"$sys_dir/\" asdf:*central-registry*)" \
    --eval "(push #P\"$ROOT_DIR/\" asdf:*central-registry*)" \
    --eval "(handler-case (progn (asdf:load-system \"$test_sys\") (asdf:test-system \"$sys\")) (error (e) (format *error-output* \"~&TEST ERROR in ~A: ~A~%\" \"$test_sys\" e) (uiop:quit 1)))" \
    --eval '(uiop:quit 0)'
}

failures=0
passed=0

for sys in $SYSTEMS; do
  if run_one_system "$sys"; then
    passed=$((passed + 1))
  else
    failures=$((failures + 1))
    printf 'FAIL: %s/tests\n' "$sys" >&2
    if [ "$FAIL_FAST" -eq 1 ]; then
      break
    fi
  fi
done

printf '\nSummary: %d passed, %d failed\n' "$passed" "$failures"

if [ "$failures" -ne 0 ]; then
  exit 1
fi
