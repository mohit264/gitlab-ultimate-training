#!/usr/bin/env bash
# pack-analysis.sh — Pack File Analysis and Repacking Script
#
# This script:
#   1. Finds the current pack file and reports its size
#   2. Runs git verify-pack -v to show object details and delta chains
#   3. Sorts objects by size to find the largest
#   4. Identifies delta chains and their depths
#   5. Runs aggressive repacking with --window and --depth parameters
#   6. Compares pack file sizes before and after
#
# Run from inside your git-internals-lab repository after running 'git gc':
#   bash solution/pack-analysis.sh
#
# Warning: git repack modifies .git/objects/pack/. This is safe for the lab
# repository but should be run with care on production repositories.

set -euo pipefail

BOLD='\033[1m'
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
RESET='\033[0m'

section() {
    echo ""
    echo -e "${BOLD}${CYAN}══════════════════════════════════════════════════${RESET}"
    echo -e "${BOLD}${CYAN}  $1${RESET}"
    echo -e "${BOLD}${CYAN}══════════════════════════════════════════════════${RESET}"
}

step() { echo -e "\n${GREEN}▶ $1${RESET}"; }
warn() { echo -e "${YELLOW}  ⚠  $1${RESET}"; }
info() { echo -e "  $1"; }

# ─────────────────────────────────────────────────────────────────────────────
# Sanity checks
# ─────────────────────────────────────────────────────────────────────────────

if ! git rev-parse --git-dir > /dev/null 2>&1; then
    echo "ERROR: Not inside a git repository."
    exit 1
fi

GIT_DIR=$(git rev-parse --git-dir)
PACK_DIR="${GIT_DIR}/objects/pack"

# ─────────────────────────────────────────────────────────────────────────────
section "STEP 1: Check for Loose Objects and Pack Files"

step "Counting loose objects"
LOOSE_COUNT=$(find "${GIT_DIR}/objects" -type f | grep -v pack | grep -v info | wc -l | tr -d ' ')
info "Loose objects: $LOOSE_COUNT"
if [ "$LOOSE_COUNT" -gt 0 ]; then
    warn "There are still $LOOSE_COUNT loose objects. Running git gc first..."
    git gc --quiet
    LOOSE_COUNT=$(find "${GIT_DIR}/objects" -type f | grep -v pack | grep -v info | wc -l | tr -d ' ')
    info "After gc — loose objects: $LOOSE_COUNT"
fi

step "Pack files"
if [ -z "$(ls -A $PACK_DIR 2>/dev/null)" ]; then
    warn "No pack files found. Creating one with 'git gc'..."
    git gc --quiet
fi

ls -lh "${PACK_DIR}/"
echo ""

PACK_FILE=$(ls "${PACK_DIR}"/*.pack 2>/dev/null | head -1)
IDX_FILE="${PACK_FILE%.pack}.idx"

if [ -z "$PACK_FILE" ]; then
    echo "ERROR: No pack file found even after gc. Check your git version and repository."
    exit 1
fi

PACK_SIZE_BEFORE=$(stat -f%z "$PACK_FILE" 2>/dev/null || stat --printf="%s" "$PACK_FILE")
info "Pack file: $PACK_FILE"
info "Pack size: $(numfmt --to=iec-i --suffix=B $PACK_SIZE_BEFORE 2>/dev/null || echo "${PACK_SIZE_BEFORE} bytes")"

# ─────────────────────────────────────────────────────────────────────────────
section "STEP 2: Inspect Pack File Contents"

step "Running git verify-pack -v (first 30 objects)"
info "Format: <sha> <type> <uncompressed-size> <compressed-size> <offset> [<depth> <base-sha>]"
info "Objects with 6+ fields are DELTA objects — they reference a base object."
echo ""
git verify-pack -v "$PACK_FILE" 2>/dev/null | grep -v "^non delta" | head -30

step "Full object count and type distribution"
git verify-pack -v "$PACK_FILE" 2>/dev/null | grep -v "^non delta" | awk '
    {
        if (NF >= 3) {
            type_counts[$2]++
            total++
            if (NF >= 6) delta++
        }
    }
    END {
        print "Total objects: " total
        print "Delta objects: " delta " (" int(delta*100/total) "% of total)"
        print "Full objects:  " (total - delta)
        print ""
        print "By type:"
        for (t in type_counts) print "  " t ": " type_counts[t]
    }
'

# ─────────────────────────────────────────────────────────────────────────────
section "STEP 3: Find Largest Objects"

step "Top 10 objects by uncompressed size"
info "Sorted by column 3 (uncompressed size), descending"
echo ""
git verify-pack -v "$PACK_FILE" 2>/dev/null | \
    grep -v "^non delta" | \
    grep -E '^[0-9a-f]{40}' | \
    sort -k3 -rn | \
    head -10 | \
    while read sha type size pack_size offset rest; do
        # Try to find the file path for this SHA
        path=$(git log --all --find-object="$sha" --diff-filter=A --name-only --format="" 2>/dev/null | head -1)
        if [ -z "$path" ]; then
            # Try another approach: check all trees
            path=$(git rev-list --all 2>/dev/null | head -20 | while read commit; do
                git ls-tree -r "$commit" 2>/dev/null | grep "^[^ ]* [^ ]* $sha" | awk '{print $NF}'
            done | head -1)
        fi
        [ -z "$path" ] && path="(tree/commit object)"
        printf "  %-12s  %-6s  %10s bytes  %s\n" "${sha:0:12}" "$type" "$size" "$path"
    done

# ─────────────────────────────────────────────────────────────────────────────
section "STEP 4: Identify Delta Chains"

step "Finding the deepest delta chains"
info "Column 6 is delta depth (only present for delta objects)"
echo ""

git verify-pack -v "$PACK_FILE" 2>/dev/null | \
    grep -v "^non delta" | \
    grep -E '^[0-9a-f]{40}' | \
    awk 'NF >= 6 { print $6, $1, $7 }' | \
    sort -rn | \
    head -15 | \
    while read depth sha base_sha; do
        printf "  depth=%-3s  %s  (base: %s)\n" "$depth" "${sha:0:16}..." "${base_sha:0:16}..."
    done

MAX_DEPTH_SHA=$(git verify-pack -v "$PACK_FILE" 2>/dev/null | \
    grep -v "^non delta" | \
    grep -E '^[0-9a-f]{40}' | \
    awk 'NF >= 6 { if ($6+0 > max) { max=$6+0; sha=$1 } } END { print sha }')

if [ -n "$MAX_DEPTH_SHA" ]; then
    MAX_DEPTH=$(git verify-pack -v "$PACK_FILE" 2>/dev/null | grep "^$MAX_DEPTH_SHA" | awk '{print $6}')
    echo ""
    info "Object with deepest delta chain:"
    info "  SHA: $MAX_DEPTH_SHA"
    info "  Depth: $MAX_DEPTH"
    info "  This means git must apply $MAX_DEPTH delta operations to reconstruct this object."
    info "  This is typically the oldest version of the most-frequently-modified file."
fi

# ─────────────────────────────────────────────────────────────────────────────
section "STEP 5: Aggressive Repacking"

step "Repacking with increased window and depth"
info "Current pack size: ${PACK_SIZE_BEFORE} bytes"
info ""
info "Running: git repack -adf --window=50 --depth=20"
info "  -a: pack all objects (don't keep existing packs)"
info "  -d: delete obsolete loose objects after packing"
info "  -f: force recomputation (don't reuse delta data from existing packs)"
info "  --window=50: compare each object against 50 candidates for delta base"
info "               (default is 10; higher = better compression, slower)"
info "  --depth=20:  maximum depth of delta chain (default 50)"
info "               (20 is a reasonable balance for lab purposes)"
echo ""

time git repack -adf --window=50 --depth=20 --quiet

step "Post-repack analysis"
NEW_PACK_FILE=$(ls "${PACK_DIR}"/*.pack 2>/dev/null | head -1)
PACK_SIZE_AFTER=$(stat -f%z "$NEW_PACK_FILE" 2>/dev/null || stat --printf="%s" "$NEW_PACK_FILE")

if [ "$PACK_SIZE_BEFORE" -gt 0 ]; then
    REDUCTION=$(( (PACK_SIZE_BEFORE - PACK_SIZE_AFTER) * 100 / PACK_SIZE_BEFORE ))
    SAVED=$((PACK_SIZE_BEFORE - PACK_SIZE_AFTER))
else
    REDUCTION=0
    SAVED=0
fi

echo ""
echo -e "${BOLD}Pack size comparison:${RESET}"
printf "  Before repack: %10s bytes  (%s)\n" "$PACK_SIZE_BEFORE" \
    "$(numfmt --to=iec-i --suffix=B $PACK_SIZE_BEFORE 2>/dev/null || echo "${PACK_SIZE_BEFORE}B")"
printf "  After repack:  %10s bytes  (%s)\n" "$PACK_SIZE_AFTER" \
    "$(numfmt --to=iec-i --suffix=B $PACK_SIZE_AFTER 2>/dev/null || echo "${PACK_SIZE_AFTER}B")"
printf "  Saved:         %10s bytes  (%d%% reduction)\n" "$SAVED" "$REDUCTION"

if [ "$REDUCTION" -gt 10 ]; then
    echo -e "\n${GREEN}✓ Significant compression improvement from tuned repacking.${RESET}"
elif [ "$REDUCTION" -gt 0 ]; then
    echo -e "\n${YELLOW}  Modest improvement. The repository may already be well-compressed,${RESET}"
    echo -e "${YELLOW}  or there is insufficient data for the window/depth tuning to help.${RESET}"
else
    echo -e "\n${YELLOW}  No size reduction (or slight increase from repack overhead).${RESET}"
    echo -e "${YELLOW}  This is normal for small repositories.${RESET}"
fi

step "Post-repack delta chain comparison"
info "Checking if repacking changed the maximum delta depth..."
NEW_MAX_DEPTH=$(git verify-pack -v "$NEW_PACK_FILE" 2>/dev/null | \
    grep -v "^non delta" | \
    grep -E '^[0-9a-f]{40}' | \
    awk 'NF >= 6 { if ($6+0 > max) max=$6+0 } END { print max+0 }')

info "Maximum delta depth before: ${MAX_DEPTH:-unknown}"
info "Maximum delta depth after:  ${NEW_MAX_DEPTH:-0}"

echo ""
echo -e "${GREEN}✓ Pack analysis complete.${RESET}"
echo ""
echo "Next exercise: run the pack index reader:"
echo "  IDX=\$(ls .git/objects/pack/*.idx | head -1)"
echo "  python3 solution/read-pack-index.py \$IDX"
