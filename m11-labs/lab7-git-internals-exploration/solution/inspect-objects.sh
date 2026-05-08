#!/usr/bin/env bash
# inspect-objects.sh — Git Object Inspection Script
#
# This script walks through all four git object types (blob, tree, commit, tag)
# using plumbing commands, then decodes a loose object using Python/zlib to
# demonstrate git's on-disk storage format.
#
# Run from inside your git-internals-lab repository:
#   bash solution/inspect-objects.sh
#
# Prerequisites:
#   - You are inside a git repository (the lab repo from Lab 7)
#   - At least 2 commits and one annotated tag exist (see README Step 1)
#   - Python 3 is installed

set -euo pipefail

BOLD='\033[1m'
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RESET='\033[0m'

section() {
    echo ""
    echo -e "${BOLD}${CYAN}═══════════════════════════════════════${RESET}"
    echo -e "${BOLD}${CYAN}  $1${RESET}"
    echo -e "${BOLD}${CYAN}═══════════════════════════════════════${RESET}"
}

step() {
    echo -e "\n${GREEN}▶ $1${RESET}"
}

note() {
    echo -e "${YELLOW}  → $1${RESET}"
}

# ─────────────────────────────────────────────────────────────────────────────
# Sanity check: are we in a git repo?
# ─────────────────────────────────────────────────────────────────────────────
if ! git rev-parse --git-dir > /dev/null 2>&1; then
    echo "ERROR: Not inside a git repository. Run this script from git-internals-lab/"
    exit 1
fi

GIT_DIR=$(git rev-parse --git-dir)

section "SECTION 1: BLOB OBJECT"

step "Finding blobs via git ls-tree -r HEAD"
# git ls-tree -r lists all tree entries recursively.
# Each line: <mode> <type> <sha> \t <path>
# Mode 100644 = regular file, 100755 = executable, 040000 = directory (tree)
git ls-tree -r HEAD
echo ""

# Grab the first blob SHA for deep inspection
BLOB_SHA=$(git ls-tree HEAD src/app.py 2>/dev/null | awk '{print $3}')
if [ -z "$BLOB_SHA" ]; then
    # Fallback: find any blob
    BLOB_SHA=$(git rev-list --objects --all | \
        while read sha path; do
            if [ -n "$path" ] && git cat-file -t "$sha" 2>/dev/null | grep -q "^blob$"; then
                echo "$sha"; break
            fi
        done)
fi

step "Inspecting blob: $BLOB_SHA"
note "git cat-file -t <sha> returns the object type"
git cat-file -t "$BLOB_SHA"

note "git cat-file -s <sha> returns the raw content size in bytes"
BLOB_SIZE=$(git cat-file -s "$BLOB_SHA")
echo "$BLOB_SIZE bytes"

note "git cat-file -p <sha> pretty-prints the content"
note "For blobs, this is the raw file content."
git cat-file -p "$BLOB_SHA"

# ─────────────────────────────────────────────────────────────────────────────
section "SECTION 2: TREE OBJECT"

step "Extracting root tree SHA from the latest commit"
# The commit object always starts with 'tree <sha>'
# This is the SHA of the root directory snapshot for that commit.
TREE_SHA=$(git cat-file -p HEAD | grep '^tree' | awk '{print $2}')
echo "Root tree SHA: $TREE_SHA"

step "Inspecting tree: $TREE_SHA"
note "git cat-file -t <tree-sha> → type"
git cat-file -t "$TREE_SHA"

note "git cat-file -p <tree-sha> → each entry: mode type sha name"
note "Mode 040000 = subdirectory (another tree object)"
note "Mode 100644 = regular file (a blob object)"
git cat-file -p "$TREE_SHA"
echo ""

# Show that a subdirectory entry is itself another tree object
SUB_TREE_SHA=$(git cat-file -p "$TREE_SHA" | grep '^040000' | head -1 | awk '{print $3}')
if [ -n "$SUB_TREE_SHA" ]; then
    note "The subdirectory entry ($SUB_TREE_SHA) is itself a tree:"
    git cat-file -p "$SUB_TREE_SHA"
fi

# ─────────────────────────────────────────────────────────────────────────────
section "SECTION 3: COMMIT OBJECT"

step "Inspecting latest commit: $(git rev-parse HEAD)"
note "A commit object contains:"
note "  tree      — the root tree SHA (complete snapshot of all files)"
note "  parent    — SHA of the parent commit (absent for the initial commit)"
note "  author    — name, email, Unix timestamp, timezone"
note "  committer — can differ from author after rebase/cherry-pick/amend"
note "  (blank line)"
note "  commit message"
echo ""
git cat-file -p HEAD
echo ""

note "The 'parent' chain is what forms the commit history graph."
note "Run 'git log --oneline' to see the commit SHAs:"
git log --oneline | head -10

# ─────────────────────────────────────────────────────────────────────────────
section "SECTION 4: TAG OBJECT"

step "Finding annotated tags"
# Lightweight tags are refs only (no tag object).
# Annotated tags create a tag object. git rev-parse <tag> gives the tag object SHA.
TAG_REF=$(git tag -l | head -1)
if [ -z "$TAG_REF" ]; then
    echo "No tags found. Create an annotated tag first:"
    echo "  git tag -a v1.0.0 -m 'First release'"
    exit 1
fi

TAG_SHA=$(git rev-parse "$TAG_REF")
echo "Tag ref: $TAG_REF"
echo "Tag SHA: $TAG_SHA"

note "git cat-file -t <tag-sha> → type"
git cat-file -t "$TAG_SHA"

note "A tag object contains:"
note "  object  — the commit SHA this tag points to"
note "  type    — 'commit' (can also tag trees, blobs, or other tags)"
note "  tag     — the tag name string"
note "  tagger  — name, email, timestamp (like author in commit)"
note "  (blank line)"
note "  tag message"
echo ""
git cat-file -p "$TAG_SHA"

echo ""
note "The two-level indirection: tag object → commit object → tree object → blob objects"
note "This allows tagging non-commit objects (rare, but valid per git spec)."

# ─────────────────────────────────────────────────────────────────────────────
section "SECTION 5: DECODE LOOSE OBJECT WITH PYTHON/ZLIB"

step "Finding the loose object file for blob $BLOB_SHA"
OBJECT_PATH="${GIT_DIR}/objects/${BLOB_SHA:0:2}/${BLOB_SHA:2}"

if [ ! -f "$OBJECT_PATH" ]; then
    echo "Loose object not found at: $OBJECT_PATH"
    echo "The object may have been packed. Run 'git unpack-objects' or check .git/objects/pack/"
    # Try to find any loose object
    LOOSE=$(find "${GIT_DIR}/objects" -type f | grep -v pack | grep -v info | head -1)
    if [ -z "$LOOSE" ]; then
        echo "No loose objects found. All objects have been packed."
        echo "Skipping zlib decode exercise."
        exit 0
    fi
    # Reconstruct the SHA from the path
    BLOB_SHA=$(echo "$LOOSE" | sed "s|${GIT_DIR}/objects/||" | tr -d '/')
    OBJECT_PATH="$LOOSE"
    echo "Using alternative object: $BLOB_SHA"
fi

echo "Object file: $OBJECT_PATH"
ls -lh "$OBJECT_PATH"
echo ""

step "Decoding loose object with Python zlib"
note "Every loose object is: zlib_compress('<type> <size>\\0<content>')"
note "The \\0 null byte separates the header from the content."
note "The SHA-1 of the raw (uncompressed) bytes IS the object's SHA."

python3 - << PYEOF
import zlib
import hashlib

object_path = "$OBJECT_PATH"
expected_sha = "$BLOB_SHA"

with open(object_path, "rb") as f:
    compressed_bytes = f.read()

print(f"Compressed size on disk:  {len(compressed_bytes):>6} bytes")

raw_bytes = zlib.decompress(compressed_bytes)
print(f"Decompressed (raw) size:  {len(raw_bytes):>6} bytes")
print(f"Compression ratio:        {len(compressed_bytes)/len(raw_bytes):.2%}")

# Header ends at the first null byte (\x00)
null_pos = raw_bytes.index(b'\x00')
header = raw_bytes[:null_pos].decode("ascii")
content = raw_bytes[null_pos + 1:]

obj_type, obj_size_str = header.split(" ", 1)
obj_size = int(obj_size_str)

print(f"\nParsed header:   '{header}'")
print(f"  Object type:   {obj_type}")
print(f"  Declared size: {obj_size} bytes")
print(f"  Actual size:   {len(content)} bytes")
print(f"  Size match:    {obj_size == len(content)}")

# Verify: SHA-1(raw_bytes) must equal the filename/object SHA
computed_sha = hashlib.sha1(raw_bytes).hexdigest()
print(f"\nSHA-1 verification:")
print(f"  Computed SHA-1: {computed_sha}")
print(f"  Expected SHA-1: {expected_sha}")
print(f"  Match: {computed_sha == expected_sha}")

print(f"\nContent preview (first 300 bytes):")
print("-" * 60)
print(content[:300].decode("utf-8", errors="replace"))
PYEOF

# ─────────────────────────────────────────────────────────────────────────────
section "SECTION 6: ALL OBJECTS SUMMARY"

step "Listing all objects in the repository by type"
note "git rev-list --objects --all lists every object SHA reachable from any ref"

echo ""
echo "SHA | Type | Size | Path"
echo "─────────────────────────────────────────────────"
git rev-list --objects --all | while read sha path; do
    obj_type=$(git cat-file -t "$sha" 2>/dev/null)
    obj_size=$(git cat-file -s "$sha" 2>/dev/null)
    printf "%-12s | %-6s | %8s | %s\n" "${sha:0:12}" "$obj_type" "$obj_size bytes" "$path"
done | sort -t'|' -k2

echo ""
echo "Object type counts:"
git rev-list --objects --all | while read sha path; do
    git cat-file -t "$sha" 2>/dev/null
done | sort | uniq -c | sort -rn

echo ""
echo -e "${GREEN}✓ Inspection complete.${RESET}"
echo "Next: run 'git gc' and then run solution/pack-analysis.sh"
