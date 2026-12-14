#!/usr/bin/env bash
# Shared entry point for integration commands.
set -euo pipefail

integration_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_dir="$(cd -- "${integration_dir}/.." && pwd)"
bundled_runtime="${repo_dir}/runtime"

# A cloud deployment package ships its dependencies under runtime/ instead of
# .venv/, so every entry point can import them without run-e2e.sh.
if [[ -d "${bundled_runtime}" ]]; then
    case ":${PYTHONPATH:-}:" in
        *":${bundled_runtime}:"*) ;;
        *) export PYTHONPATH="${bundled_runtime}${PYTHONPATH:+:${PYTHONPATH}}" ;;
    esac
fi

python_matches() {
    local python="$1" expected="${2:-}"
    "$python" -c '
import sys
expected = sys.argv[1]
version = "%d.%d" % sys.version_info[:2]
ok = sys.version_info[:2] >= (3, 12)
if expected:
    ok = version == expected
raise SystemExit(0 if ok else 1)
' "$expected" 2>/dev/null
}

find_integration_python() {
    local expected="" candidate path
    if [[ -d "${bundled_runtime}" ]]; then
        expected="3.12"
    fi
    for candidate in python3.12 python3; do
        path="$(command -v "${candidate}" 2>/dev/null || true)"
        [[ -n "${path}" ]] || continue
        if python_matches "${path}" "${expected}"; then
            printf '%s\n' "${path}"
            return 0
        fi
    done
    return 1
}

integration_manage() {
    local python requirement="Python >= 3.12"
    if [[ -n "${POLARIS_PYTHON:-}" ]]; then
        exec "$POLARIS_PYTHON" "${integration_dir}/_manage.py" "$@"
    elif [[ -x "${repo_dir}/.venv/bin/python" ]]; then
        exec "${repo_dir}/.venv/bin/python" "${integration_dir}/_manage.py" "$@"
    elif [[ ! -d "${bundled_runtime}" ]] && command -v uv >/dev/null 2>&1; then
        exec uv run --project "$repo_dir" --locked python "${integration_dir}/_manage.py" "$@"
    elif python="$(find_integration_python)"; then
        exec "$python" "${integration_dir}/_manage.py" "$@"
    else
        if [[ -d "${bundled_runtime}" ]]; then
            requirement="Python 3.12 for the bundled runtime"
        fi
        echo "ERROR: ${requirement} is required for integration commands;" \
             "set POLARIS_PYTHON to a matching interpreter" >&2
        return 1
    fi
}
