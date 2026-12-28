#!/bin/bash
# Runs one step of .github/workflows/release.yml on this Mac, with the environment its job gives it, so the release by hand and the workflow cannot differ.
#   step.sh <job> "<step name>"     ARCH=arm64|x86_64 for the jobs `app` and `desktop`, TARGET=darwin-arm64|darwin-x64|... for the job `server`
# Secrets come from the caller's environment. A step's `if:` is not looked at: calling it is the decision.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
RUN="$(ruby -ryaml -e '
  text = File.read(".github/workflows/release.yml")
  job = (YAML.respond_to?(:unsafe_load) ? YAML.unsafe_load(text) : YAML.load(text))["jobs"][ARGV[0]] or abort "step: no job #{ARGV[0]}"
  step = job["steps"].find { |s| s["name"] == ARGV[1] } or abort "step: no step \"#{ARGV[1]}\" in #{ARGV[0]}"
  print step["run"] || abort("step: \"#{ARGV[1]}\" is an action, not commands")
' "${1:?usage: step.sh <job> \"<step name>\"}" "${2:?usage: step.sh <job> \"<step name>\"}")"
case "$RUN" in *'${{'*) echo "step: \"$2\" uses an expression of Actions, so it only runs there" >&2; exit 1 ;; esac

# one for each checkout, as each job has its own runner; short, because a Unix socket's path is limited to about 100 bytes
export RUNNER_TEMP="/tmp/ci-$(basename "$PWD")"
mkdir -p "$RUNNER_TEMP"
export GITHUB_ENV="$RUNNER_TEMP/env" GITHUB_OUTPUT=/dev/null GITHUB_STEP_SUMMARY=/dev/null GITHUB_REPOSITORY=AshuLab/carrier
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_FROM_API=1 SIGNING_MODE=developer-id
VERSION="$(node -p "require('./package.json').version")"
export VERSION
# what an earlier step left for the next ones (the Sparkle signature)
touch "$GITHUB_ENV"
while IFS= read -r LINE; do export "${LINE?}"; done < "$GITHUB_ENV"

if [ "$1" = app ] || [ "$1" = desktop ]; then
  export IMAGE=Carrier
  [ "$1" = app ] || IMAGE=Carrier-Desktop
  case "${ARCH:-}" in
    arm64) export ARCH SUFFIX="" CARRIER_ARCH="" CARRIER_BUN=bun ;;
    x86_64) export ARCH SUFFIX=-intel CARRIER_ARCH=x86_64 CARRIER_BUN="arch -x86_64 bun" ;;
    *) echo "step: set ARCH to arm64 or x86_64" >&2; exit 1 ;;
  esac
fi
[ "$1" != server ] || export TARGET="${TARGET:?step: set TARGET, for example darwin-arm64}"
# the Intel engine is compiled by the x64 Bun
if [ "${CARRIER_ARCH:-}" = x86_64 ] || [ "${TARGET:-}" = darwin-x64 ]; then export PATH="$HOME/.bun/x64:$PATH"; else export PATH="$HOME/.bun/bin:$PATH"; fi

bash -e -c "$RUN"
