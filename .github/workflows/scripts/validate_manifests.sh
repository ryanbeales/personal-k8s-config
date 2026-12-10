#!/bin/bash
set -eo pipefail

# This script builds and validates Kustomize manifests for changed directories.
# It expects a list of space-separated directory paths as the first argument.

CHANGED_DIRS=$1
REPORT_FILE="pr-validation-report.md"

echo "## PR Validation Report" > "$REPORT_FILE"
echo "" >> "$REPORT_FILE"

HAS_ERRORS=false

# Helper to find the nearest directory containing a kustomization file
find_kustomization_root() {
  local dir="$1"
  # Trim trailing slashes
  dir="${dir%/}"
  while [[ "$dir" != "." && "$dir" != "/" && -n "$dir" ]]; do
    if [ -f "$dir/kustomization.yaml" ] || [ -f "$dir/Kustomization" ]; then
      echo "$dir"
      return 0
    fi
    dir=$(dirname "$dir")
  done
  # Special case for root
  if [ -f "kustomization.yaml" ] || [ -f "Kustomization" ]; then
    echo "."
    return 0
  fi
  return 1
}

# Identify all unique kustomization roots for changed files
KUSTOMIZE_ROOTS=""
for dir in $CHANGED_DIRS; do
  # Skip hidden directories (.github, .agent, etc.) and archived manifests
  if [[ "$dir" == .* || "$dir" == "archived" || "$dir" == archived/* ]]; then
    continue
  fi

  ROOT=$(find_kustomization_root "$dir") || true
  if [ -n "$ROOT" ]; then
    # Add to list if not already there (simple de-duplication)
    if [[ ! " $KUSTOMIZE_ROOTS " =~ " $ROOT " ]]; then
      KUSTOMIZE_ROOTS="$KUSTOMIZE_ROOTS $ROOT"
    fi
  fi
done

if [ -z "$KUSTOMIZE_ROOTS" ]; then
  echo "No Kustomize roots found for changed files." >> "$REPORT_FILE"
fi

# Helm 3.22.2+ / 4.3.3+ (GHSA-93vf-7wpc-3qjq) unconditionally denies external
# http(s)/file $ref in values.schema.json, breaking charts that have not yet
# inlined remote schemas (e.g. immich-charts#428). Wrap helm so `helm template`
# passes --skip-schema-validation only when a chart's schema contains an
# external $ref; rendered manifests are still schema-validated by kubeconform.
HELM_WRAPPER="/tmp/kustomize-helm-wrapper.sh"
cat << 'EOF' > "$HELM_WRAPPER"
#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == "template" ]]; then
  for arg in "${@:2}"; do
    if [[ -d "$arg" && -f "$arg/Chart.yaml" ]]; then
      if grep -rqE --include='values.schema.json' '"\$ref"[[:space:]]*:[[:space:]]*"(https?|file):' "$arg" 2>/dev/null; then
        shift
        exec helm template --skip-schema-validation "$@"
      fi
      break
    fi
  done
fi

exec helm "$@"
EOF
chmod +x "$HELM_WRAPPER"

KUSTOMIZE_FLAGS=(--enable-alpha-plugins --enable-helm --helm-command "$HELM_WRAPPER" --load-restrictor LoadRestrictionsNone)
KUBECONFORM_CACHE="/tmp/kubeconform-cache"
mkdir -p "$KUBECONFORM_CACHE"

for dir in $KUSTOMIZE_ROOTS; do
  echo "### Service: \`$dir\`" >> "$REPORT_FILE"
  echo "" >> "$REPORT_FILE"

  # Build PR manifest
  if ! kustomize build "$dir" "${KUSTOMIZE_FLAGS[@]}" > pr-manifest.yaml 2> build-error.log; then
    echo "❌ **Build Failed**" >> "$REPORT_FILE"
    echo '```' >> "$REPORT_FILE"
    cat build-error.log >> "$REPORT_FILE"
    echo '```' >> "$REPORT_FILE"
    echo "" >> "$REPORT_FILE"
    HAS_ERRORS=true
    continue
  fi


  # Static Validation
  echo "#### Static Analysis" >> "$REPORT_FILE"

  # Kubeconform (Schema Validation)
  echo "Checking schema with kubeconform..."
  if ! kubeconform -summary -ignore-missing-schemas -kubernetes-version 1.35.0 \
    -cache "$KUBECONFORM_CACHE" \
    -schema-location default \
    -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' \
    pr-manifest.yaml > kc-output.log 2>&1; then
    echo "❌ **Kubeconform Validation Failed**" >> "$REPORT_FILE"
    echo '```' >> "$REPORT_FILE"
    cat kc-output.log >> "$REPORT_FILE"
    echo '```' >> "$REPORT_FILE"
    HAS_ERRORS=true
  else
    echo "✅ Kubernetes schema validation passed." >> "$REPORT_FILE"
  fi

  # Pluto (Deprecation Detection)
  echo "Checking for deprecated APIs with pluto..."
  # pluto detect returns non-zero if it finds deprecated APIs that are removed in the target version
  if pluto detect pr-manifest.yaml -o markdown > pluto-output.log 2> pluto-error.log; then
    echo "✅ No deprecated APIs detected." >> "$REPORT_FILE"
  else
    if [ -s pluto-output.log ]; then
      echo "❌ **Pluto Detected Deprecated/Removed APIs**" >> "$REPORT_FILE"
      cat pluto-output.log >> "$REPORT_FILE"
      HAS_ERRORS=true
    else
       echo "❌ **Pluto Detection Failed (Error)**" >> "$REPORT_FILE"
       echo '```' >> "$REPORT_FILE"
       cat pluto-error.log >> "$REPORT_FILE"
       echo '```' >> "$REPORT_FILE"
       HAS_ERRORS=true
    fi
  fi

  # Container Image Existence Check
  echo "Checking container image existence..."
  # Extract unique image tags (only if there are image references to prevent grep failure under pipefail)
  if grep -E '^[[:space:]]*(-[[:space:]]*)?image:' pr-manifest.yaml > /dev/null 2>&1; then
    IMAGES=$(grep -E '^[[:space:]]*(-[[:space:]]*)?image:' pr-manifest.yaml | sed -E 's/^[[:space:]]*(-[[:space:]]*)?image:[[:space:]]*//; s/[[:space:]]*(#.*)?$//' | tr -d '"' | tr -d "'" | sort -u)

    if [ -n "$IMAGES" ]; then
      IMAGE_ERRORS=""
      for img in $IMAGES; do
        # Skip templates, variables, or empty lines
        if [[ -z "$img" || "$img" == "string" || "$img" =~ [\$\{\}] ]]; then
          continue
        fi
        echo "Checking if image exists: $img"
        if ! inspect_out=$(docker manifest inspect "$img" 2>&1); then
          if echo "$inspect_out" | grep -Ei "toomanyrequests|rate exceeded|rate limit" > /dev/null; then
            echo "⚠️ Rate limit exceeded checking image: $img. Assuming it exists."
          else
            echo "❌ Image does not exist: $img (Error: $inspect_out)"
            IMAGE_ERRORS="${IMAGE_ERRORS}\n- \`$img\`"
          fi
        else
          echo "✅ Image exists: $img"
        fi
      done

      if [ -n "$IMAGE_ERRORS" ]; then
        echo "❌ **Container Image Validation Failed**" >> "$REPORT_FILE"
        echo "The following images do not exist in their registries:" >> "$REPORT_FILE"
        echo -e "$IMAGE_ERRORS" >> "$REPORT_FILE"
        echo "" >> "$REPORT_FILE"
        HAS_ERRORS=true
      else
        echo "✅ All referenced container images exist." >> "$REPORT_FILE"
      fi
    fi
  fi

  # MoeMemos Android Client Compatibility Check (only when updating memos)
  if [[ "$dir" == "self-hosted-services/memos" ]]; then
    echo "Checking MoeMemosAndroid client compatibility for Memos server..."
    MEMOS_IMAGE_TAG=$(grep -E '^\s*image:\s*neosmemo/memos:' pr-manifest.yaml | head -n1 | awk -F: '{print $NF}' | tr -d '"' | tr -d "'" | tr -d '[:space:]')
    MEMOS_VERSION="${MEMOS_IMAGE_TAG#v}"

    AUTH_HEADER=()
    if [ -n "${GITHUB_TOKEN:-}" ]; then
      AUTH_HEADER=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
    fi

    MOEMEMOS_RELEASE_JSON=$(curl -sL "${AUTH_HEADER[@]}" https://api.github.com/repos/mudkipme/MoeMemosAndroid/releases/latest)
    MOEMEMOS_TAG=$(echo "$MOEMEMOS_RELEASE_JSON" | jq -r '.tag_name // empty')

    if [ -z "$MOEMEMOS_TAG" ]; then
      echo "❌ **MoeMemos Android Compatibility Check Failed**" >> "$REPORT_FILE"
      echo "Unable to fetch latest stable release from \`mudkipme/MoeMemosAndroid\`." >> "$REPORT_FILE"
      echo "" >> "$REPORT_FILE"
      HAS_ERRORS=true
    else
      VERSION_SUPPORT_KT=$(curl -sfL "https://raw.githubusercontent.com/mudkipme/MoeMemosAndroid/${MOEMEMOS_TAG}/app/src/main/java/me/mudkip/moememos/data/constant/MemosVersionSupport.kt" || true)
      MAX_SUPPORTED_MEMOS=$(echo "$VERSION_SUPPORT_KT" | grep -E '_MAX_VERSION\s*=\s*SemVer\(' | sed -E 's/.*SemVer\(([0-9]+),\s*([0-9]+),\s*([0-9]+)\).*/\1.\2.\3/' | sort -V | tail -n1)

      if [ -z "$MAX_SUPPORTED_MEMOS" ]; then
        echo "❌ **MoeMemos Android Compatibility Check Failed**" >> "$REPORT_FILE"
        echo "Unable to determine supported Memos version from \`mudkipme/MoeMemosAndroid\` release \`$MOEMEMOS_TAG\`." >> "$REPORT_FILE"
        echo "" >> "$REPORT_FILE"
        HAS_ERRORS=true
      else
        HIGHEST=$(printf '%s\n%s\n' "$MEMOS_VERSION" "$MAX_SUPPORTED_MEMOS" | sort -V | tail -n1)
        if [ "$HIGHEST" != "$MAX_SUPPORTED_MEMOS" ]; then
          echo "❌ **MoeMemos Android Compatibility Check Failed**" >> "$REPORT_FILE"
          echo "Memos server version \`$MEMOS_VERSION\` is not yet supported by the latest stable [MoeMemosAndroid](https://github.com/mudkipme/MoeMemosAndroid/releases/tag/$MOEMEMOS_TAG) release (\`$MOEMEMOS_TAG\`, max supported server version: \`$MAX_SUPPORTED_MEMOS\`)." >> "$REPORT_FILE"
          echo "" >> "$REPORT_FILE"
          HAS_ERRORS=true
        else
          echo "✅ MoeMemosAndroid \`$MOEMEMOS_TAG\` supports Memos server \`$MEMOS_VERSION\` (max supported: \`$MAX_SUPPORTED_MEMOS\`)." >> "$REPORT_FILE"
        fi
      fi
    fi
  fi


  # Kube-linter (Best Practices - Warning only, logs only)
  echo "Running kube-linter (warnings only in logs)..."
  kube-linter lint pr-manifest.yaml || true

  echo "" >> "$REPORT_FILE"

  # Compare with main branch

  echo "#### Manifest Diffs" >> "$REPORT_FILE"
  
  # Ensure we have the latest origin/main
  git fetch origin main --quiet || true
  
  if git checkout origin/main -- "$dir" 2>/dev/null; then
    if kustomize build "$dir" "${KUSTOMIZE_FLAGS[@]}" > base-manifest.yaml 2>/dev/null; then
      # Restore PR state immediately
      git checkout HEAD -- "$dir" 2>/dev/null
      
      # Use a temporary file for diff to avoid subshell issues with set -e
      dyff between --color off base-manifest.yaml pr-manifest.yaml > diff-output.log 2>&1 || true
      DIFF_OUTPUT=$(cat diff-output.log)
      
      if [ -z "$DIFF_OUTPUT" ]; then
        echo "No changes in generated manifests." >> "$REPORT_FILE"
      else
        echo '<details open><summary>Click to view diff</summary>' >> "$REPORT_FILE"
        echo "" >> "$REPORT_FILE"
        echo '```' >> "$REPORT_FILE"
        echo "$DIFF_OUTPUT" >> "$REPORT_FILE"
        echo '```' >> "$REPORT_FILE"
        echo '</details>' >> "$REPORT_FILE"
      fi
    else
      git checkout HEAD -- "$dir" 2>/dev/null
      echo "Unable to build base manifest (likely new service or build error in main)." >> "$REPORT_FILE"
    fi
  else
    echo "New service detected. Full manifest in diff." >> "$REPORT_FILE"
    echo '<details><summary>Click to view full manifest</summary>' >> "$REPORT_FILE"
    echo "" >> "$REPORT_FILE"
    echo '```yaml' >> "$REPORT_FILE"
    cat pr-manifest.yaml >> "$REPORT_FILE"
    echo '```' >> "$REPORT_FILE"
    echo '</details>' >> "$REPORT_FILE"
  fi
  echo "" >> "$REPORT_FILE"
done

if [ "$HAS_ERRORS" = true ]; then
  echo "Validation failed for one or more services."
  exit 1
fi
