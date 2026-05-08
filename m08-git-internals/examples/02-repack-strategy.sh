#!/usr/bin/env bash
# =============================================================================
# M08 Example 02: Git Repack Strategies
# =============================================================================
# This script documents repack strategies for repositories of different sizes
# and characteristics. All commands include explanations of the trade-offs.
#
# ─── CONCEPTUAL FOUNDATION ───────────────────────────────────────────────────
#
# git repack parameters:
#
#  --window=N    (default: 10)
#    The number of objects compared against each candidate when searching
#    for a delta base. Higher window = more delta candidates compared =
#    better compression, but O(N) time increase.
#    Rule of thumb: window * depth determines the search space.
#
#  --depth=N     (default: 50)
#    Maximum length of a delta chain. A depth-5 object requires reading
#    5 objects to reconstruct (1 base + 4 deltas). Higher depth = smaller
#    pack but slower random access. Setting depth=0 disables delta compression.
#
#  --threads=N   (default: number of CPU cores)
#    Number of parallel threads for delta compression computation.
#    Does NOT affect I/O — only delta comparison parallelism.
#    On multi-core hosts, threads=core_count is usually optimal.
#
#  -a            Repack ALL objects (including those already in packs).
#                Without -a, only loose objects are packed.
#                Required for meaningful compression optimisation.
#
#  -d            Delete loose objects and redundant packs after packing.
#                Always use with -a to clean up.
#
#  -f            Force object rewriting (useful when pack is corrupt).
#
#  --write-bitmap-index
#    Write a reachability bitmap. Dramatically speeds up `git clone` and
#    `git fetch` serving. Recommended for production Gitaly nodes.
#    Requires -a (all objects must be in one pack for bitmaps to work).
#
#  --geometric=N  (git 2.32+)
#    Geometric repacking: pack loose objects while maintaining at most N
#    existing packs. Avoids full repack while controlling pack proliferation.
#    N=2 is a common setting (Gitaly uses this).
#
# =============================================================================

set -euo pipefail

# Validate we're in a git repository
if ! git rev-parse --git-dir &>/dev/null; then
    echo "Error: not in a git repository. Run this script from a git repo root." >&2
    exit 1
fi

REPO_PATH=$(git rev-parse --git-dir)
GIT_DIR="$REPO_PATH"

# Get current repository statistics
get_repo_stats() {
    local loose
    local packed
    local size_kb
    loose=$(git count-objects | awk '{print $1}')
    packed=$(git count-objects -v | grep '^in-pack' | awk '{print $2}')
    size_kb=$(du -sk "$GIT_DIR/objects" 2>/dev/null | awk '{print $1}')
    echo "  Loose objects: $loose | Packed objects: $packed | Objects dir: ${size_kb}KB"
}

echo "=== Git Repack Strategy Reference ==="
echo ""
echo "Repository stats before any repack:"
get_repo_stats

# =============================================================================
# STRATEGY 1: Quick Maintenance (any size repository)
# Purpose: Pack loose objects without expensive delta computation.
# When to use: Daily or after many commits, between full repacks.
# Duration: Seconds to minutes (depends on loose object count).
# =============================================================================
echo ""
echo "──────────────────────────────────────────────────────────────────"
echo "STRATEGY 1: Quick Maintenance Repack"
echo "  Packs only loose objects, does not touch existing packs."
echo "  Low impact, suitable for frequent automated execution."
echo "──────────────────────────────────────────────────────────────────"

# DRY RUN: print the command and explain it
cat <<'STRATEGY1'
Command:
  git pack-objects --incremental --compression=1 \
    .git/objects/pack/pack < /dev/null

Simpler equivalent:
  git repack -d

What it does:
  - Packs loose objects into a new pack file
  - Does NOT repack existing packs (faster)
  - Deletes loose objects after packing (-d)
  - Uses default window=10, depth=50

When Gitaly runs this:
  Gitaly's housekeeping task runs this automatically after every write
  operation (push, merge). It keeps the loose object count < 6,700.

Recommended schedule: Continuous (automatic) or every 15 minutes.
STRATEGY1

# ACTUAL COMMAND (uncomment to run):
# git repack -d
# Followed by:
# git prune --expire=2.weeks.ago  # Remove loose objects older than 2 weeks

echo ""
echo "Stats after Strategy 1 (if run):"
get_repo_stats

# =============================================================================
# STRATEGY 2: Small Repository (< 1GB, < 100k objects)
# Purpose: Full repack with moderate compression optimisation.
# When to use: Weekly maintenance on small repos.
# Duration: 1-5 minutes.
# =============================================================================
echo ""
echo "──────────────────────────────────────────────────────────────────"
echo "STRATEGY 2: Small Repository Full Repack"
echo "  Repository size: < 1 GB | Objects: < 100,000"
echo "  Full repack with standard parameters."
echo "──────────────────────────────────────────────────────────────────"

cat <<'STRATEGY2'
Command:
  git repack \
    -a \           # Repack ALL objects (not just loose)
    -d \           # Delete loose objects and redundant packs after
    --window=10 \  # Compare 10 objects per candidate (default)
    --depth=20 \   # Max delta chain depth of 20
    --write-bitmap-index  # Write reachability bitmap for faster clone/fetch

Why depth=20 (not default 50):
  For small repos, depth=20 is a reasonable balance:
  - Reconstruction requires at most 20 sequential reads
  - Still achieves good compression
  - Faster random access than depth=50

Expected outcomes:
  - Pack file 20-40% smaller than pre-repack
  - Clone/fetch faster (bitmap cache)
  - All objects in one pack file

Gitaly equivalent config (gitaly.toml):
  [pack]
    depth = 20
    window = 10
    writeBitmaps = true
STRATEGY2

# ACTUAL COMMAND (uncomment to run):
# time git repack -a -d --window=10 --depth=20 --write-bitmap-index

# =============================================================================
# STRATEGY 3: Medium Repository (1GB - 10GB, 100k - 1M objects)
# Purpose: Optimised full repack with higher window for better compression.
# When to use: Weekly maintenance.
# Duration: 10-60 minutes.
# =============================================================================
echo ""
echo "──────────────────────────────────────────────────────────────────"
echo "STRATEGY 3: Medium Repository Repack"
echo "  Repository size: 1-10 GB | Objects: 100k - 1M"
echo "  Higher window for better compression, moderate depth."
echo "──────────────────────────────────────────────────────────────────"

cat <<'STRATEGY3'
Command:
  git repack \
    -a -d \
    --window=50 \      # Higher window = more delta candidates = better compression
    --depth=20 \       # Keep depth moderate for read performance
    --threads=4 \      # Limit threads if this runs on a shared Gitaly node
    --write-bitmap-index

Key parameter trade-offs:
  window=50 vs window=10:
    - window=50 compares 5x more candidates per object
    - Typically yields 10-25% better compression than window=10
    - CPU time scales roughly linearly with window
    - Memory usage: ~100MB per window unit for large objects
    - On a 4-core host, 50 * depth objects are compared per thread

  Why limit --threads on shared Gitaly?
    During repack, Git uses multiple threads for delta compression.
    On a Gitaly node serving live traffic, unrestricted threads
    can saturate CPU and cause request latency spikes.
    Limit threads to leave capacity for serving read requests.
    Recommendation: threads = max(1, num_cores / 2) during peak hours.

Recommended schedule:
  - Run weekly during low-traffic window (e.g., Sunday 02:00 UTC)
  - Or after bulk imports (migrating repos to GitLab)
STRATEGY3

# ACTUAL COMMAND (uncomment to run):
# THREADS=$(nproc --ignore=2)  # Use all cores minus 2
# time git repack -a -d --window=50 --depth=20 --threads="${THREADS}" --write-bitmap-index

# =============================================================================
# STRATEGY 4: Large Repository (> 10GB, > 1M objects)
# Purpose: Careful, resource-controlled full repack.
# When to use: Monthly or after major bulk operations.
# Duration: 1-8 hours.
# =============================================================================
echo ""
echo "──────────────────────────────────────────────────────────────────"
echo "STRATEGY 4: Large Repository Repack"
echo "  Repository size: > 10 GB | Objects: > 1M"
echo "  High window, controlled threads, off-peak execution."
echo "──────────────────────────────────────────────────────────────────"

cat <<'STRATEGY4'
Command:
  # Step 1: Set git config for this repack operation
  git config pack.deltaCacheSize 2g     # Allow 2GB delta cache
  git config pack.packSizeLimit 2g      # Split into 2GB packs (avoid single massive file)
  git config pack.threads 4             # Leave cores for serving traffic

  # Step 2: Run the full repack
  git repack \
    -a -d \
    --window=100 \     # High window for maximum compression
    --depth=20 \       # Keep depth low for read performance despite larger pack
    --threads=4 \
    --write-bitmap-index \
    --cruft             # Move unreachable objects to a separate "cruft" pack
                        # instead of deleting them immediately (safer)

  # Step 3: Clean up loose objects older than 2 weeks
  git prune --expire=2.weeks.ago

Why window=100 for large repos:
  Large repositories typically have many similar files (e.g., log files,
  generated code, multiple versions of large binary configs). window=100
  gives Git more candidates to find good delta bases, which is especially
  important for repos that are large precisely because of many similar files.

  WARNING: window=100 with pack.deltaCacheSize not set can cause OOM.
  Always set deltaCacheSize to a value the server can sustain.
  Rule of thumb: deltaCacheSize ≈ window × 1-2 MB per active thread.

What is --cruft?
  Without --cruft: unreachable objects (commits no longer reachable from
  any ref) are pruned immediately (deleted from disk).
  With --cruft: unreachable objects are packed into a "cruft pack" with
  mtimes recorded. They are retained for the grace period (default 2 weeks)
  and then pruned. This prevents race conditions where a push creates an
  object that is temporarily unreachable during repack.

  Always use --cruft on production Gitaly nodes.

Gitaly's approach for large repos:
  Gitaly uses --geometric=2 for routine maintenance instead of full repacks:
  - Packs loose objects into a new pack
  - Merges smaller packs into larger ones geometrically
  - Avoids recomputing ALL deltas every time
  - Full repacks (--window=50, -a) scheduled monthly or after bulk imports
STRATEGY4

# ACTUAL COMMAND (uncomment to run):
# git config pack.deltaCacheSize 2g
# git config pack.packSizeLimit 2g
# time git repack -a -d --window=100 --depth=20 --threads=4 --write-bitmap-index --cruft
# git prune --expire=2.weeks.ago

# =============================================================================
# STRATEGY 5: Geometric Repack (Gitaly's Preferred Strategy)
# Purpose: Incremental, low-impact packing for always-on production nodes.
# When to use: After every push (automated), or frequently.
# Duration: Seconds to minutes.
# =============================================================================
echo ""
echo "──────────────────────────────────────────────────────────────────"
echo "STRATEGY 5: Geometric Repack (Gitaly Default)"
echo "  Low-impact incremental packing."
echo "  This is what Gitaly's housekeeping does automatically."
echo "──────────────────────────────────────────────────────────────────"

cat <<'STRATEGY5'
Command:
  git repack \
    -d \
    --geometric=2 \     # Maintain at most log2(total_packs) packs
    --write-bitmap-index

What --geometric=2 does:
  Geometric repacking keeps packs in a geometric progression.
  With factor=2, if you have packs of sizes [P1, P2, P3, ...]:
    - If P1 >= factor * P2, merge the smaller packs
    - This ensures pack sizes are always in ratio 1:2:4:8:...
    - Limits total pack count to O(log N) where N = number of packs
    - Prevents "pack explosion" without requiring a full repack

  Example:
    After 100 pushes, you might have 100 small packs.
    --geometric=2 collapses them into ~7 packs (log2(100) ≈ 7).
    After each merge, the larger packs remain untouched.

  vs full repack (-a):
    - Geometric only recomputes deltas for merged packs
    - Much faster (minutes vs hours for large repos)
    - Slightly less compression than a full repack with --window=100
    - Better for production nodes where downtime is unacceptable

Gitaly's housekeeping pipeline:
  1. After each push: git pack-objects (pack loose objects only)
  2. Every N pushes: git repack --geometric=2 (consolidate packs)
  3. Weekly: git repack -a --window=50 --depth=20 (full optimisation)
  4. After bulk import: git repack -a --window=100 --depth=20 (aggressive)
STRATEGY5

# ACTUAL COMMAND (uncomment to run):
# git repack -d --geometric=2 --write-bitmap-index

# =============================================================================
# POST-REPACK VERIFICATION
# =============================================================================
echo ""
echo "──────────────────────────────────────────────────────────────────"
echo "POST-REPACK VERIFICATION COMMANDS"
echo "──────────────────────────────────────────────────────────────────"

cat <<'VERIFY'
# 1. Verify object store integrity
git fsck --full --no-dangling
# Expected: no output (no errors)
# Common errors to watch for:
#   "dangling commit/blob/tree" = unreachable objects (usually OK)
#   "missing blob/tree/commit" = CORRUPTION — investigate immediately
#   "error in commit/tree" = object corruption

# 2. Show pack statistics
git count-objects -v
# Expected output:
#   count: 0                ← loose objects (should be ~0 after repack)
#   size: 0                 ← loose object size in KB
#   in-pack: 152847         ← objects in pack files
#   packs: 1                ← number of pack files (1 = fully consolidated)
#   size-pack: 234891       ← total pack size in KB
#   prune-packable: 0       ← loose objects also in packs (should be 0)
#   garbage: 0              ← objects in pack dir not referenced by idx

# 3. Verify the pack index
PACK=$(find .git/objects/pack -name "*.pack" | head -1)
IDX="${PACK%.pack}.idx"
git verify-pack "$IDX"
# Should complete without error

# 4. Confirm bitmap was written
ls -la .git/objects/pack/*.bitmap
# Should show a .bitmap file if --write-bitmap-index was used

# 5. Check overall repo health
git rev-parse HEAD  # Should return the HEAD SHA without error
git log --oneline -5  # Should work normally
VERIFY

echo ""
echo "=== Repack Strategy Reference Complete ==="
echo ""
echo "Repository stats:"
get_repo_stats
