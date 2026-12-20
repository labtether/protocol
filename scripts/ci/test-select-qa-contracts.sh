#!/usr/bin/env bash
set -Eeuo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
selector="${repo_root}/scripts/ci/select-qa-contracts.sh"
tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/labtether-qa-selector-test.XXXXXX")"
cleanup() {
  rm -rf -- "${tmp_dir}"
}
trap cleanup EXIT

printf '%s\n' "message.go" > "${tmp_dir}/files"
output="$(GITHUB_OUTPUT="${tmp_dir}/message-output" "${selector}" --files-from "${tmp_dir}/files")"
grep -Fxq 'go_checks_required=true' "${tmp_dir}/message-output"
grep -Fq "QA contract consumer-compatibility:" <<< "${output}"

grep -Fq "QA contract rust-parity:" <<< "${output}"

printf '%s\n' "rust/src/files.rs" > "${tmp_dir}/files"
output="$(GITHUB_OUTPUT="${tmp_dir}/rust-output" "${selector}" --files-from "${tmp_dir}/files")"
grep -Fxq 'checks_required=true' "${tmp_dir}/rust-output"
grep -Fxq 'go_checks_required=false' "${tmp_dir}/rust-output"
grep -Fq "QA contract rust-parity:" <<< "${output}"
if grep -Fq "QA contract consumer-compatibility:" <<< "${output}"; then
  echo "Rust-only change unexpectedly selected the Go consumers" >&2
  exit 1
fi

for doc in README.md localagent/README.md rust/README.md; do
  printf '%s\n' "${doc}" > "${tmp_dir}/files"
  : > "${tmp_dir}/doc-output"
  GITHUB_OUTPUT="${tmp_dir}/doc-output" "${selector}" --files-from "${tmp_dir}/files" >/dev/null
  grep -Fxq 'checks_required=false' "${tmp_dir}/doc-output"
  grep -Fxq 'go_checks_required=false' "${tmp_dir}/doc-output"
done

printf '%s\n' "localagent/codes.go" > "${tmp_dir}/files"
output="$(GITHUB_OUTPUT="${tmp_dir}/localagent-output" "${selector}" --files-from "${tmp_dir}/files")"
grep -Fxq 'checks_required=true' "${tmp_dir}/localagent-output"
grep -Fxq 'go_checks_required=true' "${tmp_dir}/localagent-output"
grep -Fq "QA contract consumer-compatibility:" <<< "${output}"
if grep -Fq "QA contract rust-parity:" <<< "${output}"; then
  echo "localagent Go change unexpectedly selected Rust parity" >&2
  exit 1
fi

printf '%s\n' "go.mod" > "${tmp_dir}/files"
output="$(GITHUB_OUTPUT="${tmp_dir}/gomod-output" "${selector}" --files-from "${tmp_dir}/files")"
grep -Fxq 'go_checks_required=true' "${tmp_dir}/gomod-output"
grep -Fq "QA contract consumer-compatibility:" <<< "${output}"
if grep -Fq "QA contract rust-parity:" <<< "${output}"; then
  echo "go.mod change unexpectedly selected Rust parity" >&2
  exit 1
fi

for source in agent_runtime.go docker_endpoint.go remote_access.go system_operations.go; do
  printf '%s\n' "${source}" > "${tmp_dir}/files"
  output="$("${selector}" --files-from "${tmp_dir}/files")"
  grep -Fq "QA contract consumer-compatibility:" <<< "${output}"
done

printf '%s\n' "power_test.go" > "${tmp_dir}/files"
output="$(GITHUB_OUTPUT="${tmp_dir}/test-output" "${selector}" --files-from "${tmp_dir}/files")"
grep -Fxq 'go_checks_required=true' "${tmp_dir}/test-output"
if grep -Fq "QA contract consumer-compatibility:" <<< "${output}"; then
  echo "test-only change unexpectedly selected downstream compatibility" >&2
  exit 1
fi

output="$(GITHUB_OUTPUT="${tmp_dir}/full-output" "${selector}" --mode full --base '' --head HEAD)"
grep -Fxq 'go_checks_required=true' "${tmp_dir}/full-output"
grep -Fq "QA contract consumer-compatibility:" <<< "${output}"

# Manual dispatch has no before/base SHA; it must still run every contract.
output="$(GITHUB_OUTPUT="${tmp_dir}/manual-output" "${selector}" --base '' --head HEAD)"
grep -Fxq 'mode=full' "${tmp_dir}/manual-output"
grep -Fxq 'checks_required=true' "${tmp_dir}/manual-output"
grep -Fxq 'go_checks_required=true' "${tmp_dir}/manual-output"
grep -Fq "QA contract consumer-compatibility:" <<< "${output}"

if "${selector}" --base >/dev/null 2>&1; then
  echo "missing --base argument was accepted" >&2
  exit 1
fi

output="$(GITHUB_OUTPUT="${tmp_dir}/zero-output" "${selector}" --base 0000000000000000000000000000000000000000 --head HEAD)"
grep -Fxq 'go_checks_required=true' "${tmp_dir}/zero-output"
grep -Fq "QA contract consumer-compatibility:" <<< "${output}"

printf 'broken\trow\n' > "${tmp_dir}/bad-manifest"
if "${selector}" --files-from "${tmp_dir}/files" --manifest "${tmp_dir}/bad-manifest" >/dev/null 2>&1; then
  echo "malformed QA manifest was accepted" >&2
  exit 1
fi

echo "QA contract selector tests passed"
