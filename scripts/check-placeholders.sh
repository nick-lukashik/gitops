#!/usr/bin/env bash
# Nothing that would break prod on a merge: a SealedSecret with no values in
# platform/ or apps/<service>/prod (a data store without its password, a broker
# without its users file), or the placeholder digest of a service whose first
# image is not built yet (sha256:feedface…, apps/README.md "New service"), or the
# placeholder keySha256 of a model gateway client whose key is not made yet
# (feedface…, LLM_CLIENTS of apps/llm-gateway/prod).
# A branch that prepares a rollout (ROLLOUT-V1) runs the other checks with
# ALLOW_PLACEHOLDERS=1; CI never sets it, so such a PR stays red until the owner
# seals the values and the real digests are in.
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

HEX=feedfacefeedfacefeedfacefeedfacefeedfacefeedfacefeedfacefeedface
PLACEHOLDER=sha256:$HEX

paths=()
while read -r f; do
  [[ -f $REPO/$f ]] || continue
  case $f in
    apps/_*) continue ;;
    apps/*/prod/*.yaml | platform/*.yaml) paths+=("/repo/$f") ;;
  esac
done < <(cd "$REPO" && find apps platform -name '*.yaml' | sort)

empty=$(yq e -N -r 'select(.kind == "SealedSecret" and ((.spec.encryptedData // {}) | length) == 0) |
  filename + ": " + (.metadata.name // "?")' "${paths[@]}")
digests=$(cd "$REPO" && grep -l -- "$PLACEHOLDER" apps/*/prod/kustomization.yaml 2>/dev/null | grep -v '^apps/_' || true)
keys=$(cd "$REPO" && grep -o -- "\"name\":\"[a-z0-9-]*\",\"keySha256\":\"$HEX\"" apps/*/prod/kustomization.yaml 2>/dev/null |
  grep -v '^apps/_' | sed -E 's/^([^:]+):"name":"([^"]+)".*/\1: \2/' || true)

if [[ -z $empty && -z $digests && -z $keys ]]; then
  echo "ok   no placeholder secret, digest or client key hash"
  exit 0
fi
[[ -n $empty ]] && printf 'placeholder SealedSecret (seal it, SECRETS.md):\n%s\n' "$empty" >&2
[[ -n $digests ]] && printf 'placeholder digest (the first image, apps/README.md):\n%s\n' "$digests" >&2
[[ -n $keys ]] && printf 'placeholder client key hash (LLM_CLIENTS, SECRETS.md "Model gateway"):\n%s\n' "$keys" >&2
if [[ ${ALLOW_PLACEHOLDERS:-} == 1 ]]; then
  echo "warn placeholders allowed by ALLOW_PLACEHOLDERS=1: never merge this"
  exit 0
fi
echo "FAIL: placeholders would break prod on a merge" >&2
exit 1
