#!/usr/bin/env bash
# =============================================================================
# M08 Example 01: Git Object Inspection — Plumbing Commands Reference
# =============================================================================
# This script demonstrates git's low-level plumbing commands for inspecting
# the internal object store. These commands are the foundation for understanding
# how Gitaly manages Git data and how to diagnose repository issues.
#
# Run this in any git repository. Some commands require a pack file to exist
# (run 'git gc' first if working with a fresh repo).
#
# SECTIONS:
#   1. Inspect loose blob objects
#   2. Inspect tree objects
#   3. Inspect commit objects
#   4. Inspect annotated tag objects
#   5. Read pack file contents
#   6. Read pack index
#   7. Trace delta chains
#   8. Hash custom content
# =============================================================================

set -euo pipefail

# Colours for readability
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Colour

heading() {
    echo -e "\n${BLUE}═══════════════════════════════════════════════${NC}"
    echo -e "${BLUE}  $1${NC}"
    echo -e "${BLUE}═══════════════════════════════════════════════${NC}"
}

info() {
    echo -e "${YELLOW}  ▶ $1${NC}"
}

# =============================================================================
# SECTION 1: Inspecting Blob Objects
# =============================================================================
heading "1. BLOB OBJECT INSPECTION"

# git cat-file is the primary plumbing command for reading objects.
# -t: print the object type
# -s: print the object size (uncompressed)
# -p: print the object contents (pretty-print)

# Get the SHA of HEAD's version of README.md (if it exists)
if git ls-files --error-unmatch README.md &>/dev/null 2>&1; then
    README_SHA=$(git ls-tree HEAD -- README.md | awk '{print $3}')
    echo ""
    info "README.md blob SHA: $README_SHA"

    # What type is this object?
    info "Object type:"
    git cat-file -t "$README_SHA"
    # Expected output: blob

    # How large is it (uncompressed)?
    info "Object size (bytes, uncompressed):"
    git cat-file -s "$README_SHA"

    # Print the contents
    info "Object contents (first 5 lines):"
    git cat-file -p "$README_SHA" | head -5
fi

# =============================================================================
# SECTION 2: Inspecting Tree Objects
# =============================================================================
heading "2. TREE OBJECT INSPECTION"

# The root tree SHA for the current HEAD commit
HEAD_TREE=$(git cat-file -p HEAD | grep '^tree' | awk '{print $2}')
echo ""
info "HEAD root tree SHA: $HEAD_TREE"

info "Tree contents (mode, type, SHA, name):"
git cat-file -p "$HEAD_TREE"
# Output format: <mode> SP <type> SP <SHA> TAB <name>
# Mode values:
#   100644 = regular file
#   100755 = executable file
#   120000 = symbolic link
#   040000 = directory (subtree)
#   160000 = git submodule (gitlink)

echo ""
info "Explanation of output columns:"
echo "  Mode    | Type   | SHA                                      | Name"
echo "  --------|--------|------------------------------------------|----------"
echo "  100644  | blob   | <40-char SHA of file content>           | filename"
echo "  040000  | tree   | <40-char SHA of subtree>                | dirname/"
echo "  100755  | blob   | <SHA>                                   | script.sh"

# =============================================================================
# SECTION 3: Inspecting Commit Objects
# =============================================================================
heading "3. COMMIT OBJECT INSPECTION"

echo ""
info "Current HEAD commit object:"
git cat-file -p HEAD
# Output fields:
#   tree    <SHA>       ← the root tree for this commit
#   parent  <SHA>       ← parent commit(s); merge commits have 2+ parents
#   author  Name <email> <unix-timestamp> <tz-offset>
#   committer Name <email> <unix-timestamp> <tz-offset>
#   <blank line>
#   <commit message>

echo ""
info "Walking the commit graph (last 3 commits):"
# git rev-list: lists commit SHAs in reverse chronological order
git rev-list HEAD --count
COMMITS=$(git rev-list HEAD -3)
for sha in $COMMITS; do
    echo ""
    echo "  Commit: $sha"
    echo "  Author: $(git cat-file -p "$sha" | grep '^author' | head -1)"
    echo "  Parent: $(git cat-file -p "$sha" | grep '^parent' | head -1 || echo '  (no parent = root commit)')"
    echo "  Tree:   $(git cat-file -p "$sha" | grep '^tree' | head -1)"
done

echo ""
info "The commit SHA is computed from ALL of these fields."
info "Changing any field (including timestamp) changes the SHA."
info "This is why 'git commit --amend' produces a new SHA."

# =============================================================================
# SECTION 4: Inspecting Annotated Tag Objects
# =============================================================================
heading "4. ANNOTATED TAG OBJECT INSPECTION"

# List all annotated tags (annotated tags have a tag object; lightweight tags don't)
ANNOTATED_TAGS=$(git for-each-ref --format='%(refname:short) %(objecttype)' refs/tags | grep ' tag$' | awk '{print $1}')

if [ -n "$ANNOTATED_TAGS" ]; then
    TAG=$(echo "$ANNOTATED_TAGS" | head -1)
    TAG_SHA=$(git rev-parse "$TAG")
    info "Annotated tag: $TAG (SHA: $TAG_SHA)"
    git cat-file -p "$TAG_SHA"
    # Output fields:
    #   object  <SHA>   ← the commit (or other object) this tag points to
    #   type    commit
    #   tag     <tag-name>
    #   tagger  Name <email> <timestamp> <tz>
    #   <blank>
    #   <tag message>

    echo ""
    info "For signed tags, the message includes a PGP signature block."
    info "Lightweight tags are just refs pointing directly to a commit (no tag object)."
else
    echo "  (No annotated tags found in this repository)"
    info "To create an annotated tag: git tag -a v1.0.0 -m 'Release v1.0.0'"
fi

# =============================================================================
# SECTION 5: Reading Pack File Contents
# =============================================================================
heading "5. PACK FILE INSPECTION"

# Find pack files in the current repository
PACK_DIR=".git/objects/pack"
PACK_FILES=$(find "$PACK_DIR" -name "*.pack" 2>/dev/null | head -3)

if [ -z "$PACK_FILES" ]; then
    info "No pack files found. Running 'git gc' to create one..."
    git gc --quiet
    PACK_FILES=$(find "$PACK_DIR" -name "*.pack" 2>/dev/null | head -1)
fi

for PACK in $PACK_FILES; do
    IDX="${PACK%.pack}.idx"
    echo ""
    info "Pack file: $(basename $PACK)"

    # git verify-pack: validates and reports pack file contents
    # -v: verbose output
    # Output columns: SHA  type  uncompressed-size  packed-size  pack-offset  [delta-depth  base-SHA-or-offset]
    info "Pack file summary (all object types):"
    git verify-pack -v "$IDX" 2>/dev/null | \
        awk '{print $2}' | sort | uniq -c | sort -rn | head -10

    info "10 largest objects in pack (by uncompressed size):"
    git verify-pack -v "$IDX" 2>/dev/null | \
        grep -v "^pack" | \
        sort -k3 -n -r | \
        head -10 | \
        awk '{printf "  %-10s %-10s uncompressed=%-10s packed=%-10s\n", $1, $2, $3, $4}'

    info "Deepest delta chains:"
    git verify-pack -v "$IDX" 2>/dev/null | \
        awk 'NF==7 {print $6, $1, $2}' | \
        sort -n -r | \
        head -5 | \
        awk '{printf "  depth=%-5s SHA=%s type=%s\n", $1, $2, $3}'
done

# =============================================================================
# SECTION 6: Pack Index (fanout table inspection)
# =============================================================================
heading "6. PACK INDEX — UNDERSTANDING O(log n) LOOKUP"

echo ""
info "The pack index uses a fan-out table for fast SHA lookup."
info "fan_out[n] = count of SHAs with first byte ≤ n"
echo ""

# Show object count per first SHA byte using git cat-file
# This simulates what the fanout table represents
info "Object distribution by first SHA byte (top 5 buckets):"
git cat-file --batch-all-objects --batch-check='%(objectname)' 2>/dev/null | \
    awk '{print substr($1,1,2)}' | \
    sort | uniq -c | sort -rn | head -5 | \
    awk '{printf "  Bucket 0x%s: %d objects\n", $2, $1}'

echo ""
info "To look up SHA abc123...:"
echo "  1. fan_out[0xa] gives upper bound on position"
echo "  2. fan_out[0x9] gives lower bound"
echo "  3. Binary search in sorted SHA list between bounds"
echo "  4. Found at index i → read pack offset from offset_table[i]"
echo "  5. Seek to offset in .pack file → read and decompress"

# =============================================================================
# SECTION 7: Tracing Delta Chains
# =============================================================================
heading "7. DELTA CHAIN TRACING"

echo ""
info "Finding objects with delta bases (OFS_DELTA or REF_DELTA)..."

# Pack files must exist for this
if [ -n "$PACK_FILES" ]; then
    PACK=$(echo "$PACK_FILES" | head -1)
    IDX="${PACK%.pack}.idx"

    info "Objects that ARE delta-compressed (have a base object):"
    # verify-pack with -v shows 7 columns for delta objects (6 for base objects)
    git verify-pack -v "$IDX" 2>/dev/null | \
        awk 'NF==7 {print "  depth=" $6 " SHA=" $1 " type=" $2 " base_offset=" $7}' | \
        head -10

    echo ""
    info "Objects that are BASE objects (not delta-compressed):"
    # Base objects have 6 columns
    git verify-pack -v "$IDX" 2>/dev/null | \
        awk 'NF==6 && $2 != "pack" {print "  SHA=" $1 " type=" $2 " size=" $3}' | \
        head -5
fi

# =============================================================================
# SECTION 8: Hashing Custom Content
# =============================================================================
heading "8. HASHING CUSTOM CONTENT — git hash-object"

echo ""
info "Computing the SHA Git would assign to custom content:"

# git hash-object computes what SHA Git would use for given content
# without actually storing the object
echo "Hello, Git!" | git hash-object --stdin
info "↑ This is SHA1('blob 12\0Hello, Git!\n') — the exact hash Git uses"

# -w flag writes the object to the object store
echo ""
info "Writing a custom blob to the object store with -w:"
CUSTOM_SHA=$(echo "This is a custom blob for training" | git hash-object -w --stdin)
echo "  Written with SHA: $CUSTOM_SHA"
echo "  Verification:"
git cat-file -t "$CUSTOM_SHA"
git cat-file -p "$CUSTOM_SHA"

echo ""
info "The object now exists as a loose object:"
ls -la ".git/objects/${CUSTOM_SHA:0:2}/${CUSTOM_SHA:2}"

echo ""
info "Cleanup: remove the custom test object"
rm -f ".git/objects/${CUSTOM_SHA:0:2}/${CUSTOM_SHA:2}"

# =============================================================================
# SECTION 9: Listing Staged Files (Index)
# =============================================================================
heading "9. GIT INDEX (STAGING AREA) INSPECTION"

echo ""
info "git ls-files: show what's in the index (staging area)"
git ls-files --stage | head -10
# Output: <mode> <SHA> <stage-number> <path>
# mode:    file permissions (100644 = regular file)
# SHA:     blob SHA of the staged content
# stage:   0 = normal; 1,2,3 = during merge conflicts (common ancestor, ours, theirs)
# path:    relative path from repo root

echo ""
info "stage=0 is normal. During a merge conflict, entries with the same"
info "path appear at stages 1 (base), 2 (ours), and 3 (theirs)."

echo ""
echo -e "${GREEN}Done! Git internals inspection complete.${NC}"
echo "For deeper exploration, see also:"
echo "  git fsck --full          # Check object store integrity"
echo "  git count-objects -v     # Count loose and packed objects"
echo "  git rev-list --objects --all | wc -l  # Total object count"
