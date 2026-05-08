# Lab 7 — Git Internals Deep Dive

**Module:** M08 — Git Internals & Pack File Mechanics  
**Duration:** 75 minutes  
**Difficulty:** L4 Expert  
**Track:** Advanced Enterprise

---

## Learning Objectives

By the end of this lab you will be able to:

1. Identify and inspect the four git object types (blob, tree, commit, tag) using plumbing commands.
2. Manually decode a loose object file using Python's `zlib` library, exposing the raw header and content format.
3. Understand the pack file format: when it is created, what is stored in it, and how delta compression works.
4. Use `git verify-pack -v` to inspect pack file contents and identify delta chains.
5. Analyse pack index structure using a Python script to understand the O(log n) binary search layout.
6. Tune repacking parameters and measure size reduction before and after.

---

## Prerequisites

- Git 2.35+ installed locally
- Python 3.8+ installed (for the zlib decode and pack index exercises)
- A terminal with zsh or bash
- Completion of M08 module (or strong familiarity with git's object model)

---

## Step-by-Step Instructions

### Step 1 — Initialize a Fresh Repo and Create Commits

All exercises in this lab use a clean local repository to keep the object store small and easy to inspect.

```bash
mkdir ~/git-internals-lab && cd ~/git-internals-lab
git init

# Configure a local identity so commit objects have proper author metadata
git config user.email "lab@training.local"
git config user.name "Lab User"

# Create some content files with realistic variation
echo "# Git Internals Lab" > README.md
mkdir -p src
cat > src/app.py << 'EOF'
def greet(name):
    return f"Hello, {name}!"

def main():
    print(greet("World"))

if __name__ == "__main__":
    main()
EOF

cat > src/utils.py << 'EOF'
import hashlib

def sha256_hex(data: str) -> str:
    return hashlib.sha256(data.encode()).hexdigest()

def truncate(s: str, max_len: int = 80) -> str:
    return s[:max_len] + "..." if len(s) > max_len else s
EOF

# First commit
git add .
git commit -m "Initial commit: add README and source files"

# Modify app.py to create a new blob object (the original blob still exists)
cat >> src/app.py << 'EOF'

def farewell(name):
    return f"Goodbye, {name}!"
EOF

git add src/app.py
git commit -m "Add farewell function to app.py"

# Add a data file — binary-ish content for delta compression observation
python3 -c "
import json, random, string
random.seed(42)
data = [{'id': i, 'key': ''.join(random.choices(string.ascii_lowercase, k=8)), 'value': random.randint(1,1000)} for i in range(50)]
print(json.dumps(data, indent=2))
" > data/records.json
mkdir -p data
python3 -c "
import json, random, string
random.seed(42)
data = [{'id': i, 'key': ''.join(random.choices(string.ascii_lowercase, k=8)), 'value': random.randint(1,1000)} for i in range(50)]
print(json.dumps(data, indent=2))
" > data/records.json

git add data/records.json
git commit -m "Add sample records data file"

# Create an annotated tag — this produces a tag object (not just a ref)
git tag -a v1.0.0 -m "First release — lab exploration tag"
```

After these commands you have:
- 3 commits (3 commit objects)
- Multiple blob objects (one per file version — `src/app.py` has 2 blobs)
- Multiple tree objects (one per directory snapshot per commit)
- 1 tag object (the annotated `v1.0.0` tag)

---

### Step 2 — Inspect All Four Object Types with `git cat-file`

Use `git cat-file` to read every object type. Work through each one below.

**Find a blob SHA (file content object):**

```bash
# List all objects in the repo
git rev-list --objects --all | sort -k2

# Or use git ls-tree to see the blobs in the latest commit's tree
git ls-tree -r HEAD
```

Record the SHA of the blob for `src/app.py`:

```bash
BLOB_SHA=$(git ls-tree HEAD src/app.py | awk '{print $3}')
echo "Blob SHA: $BLOB_SHA"

# Inspect the type
git cat-file -t $BLOB_SHA   # → blob

# Inspect the content
git cat-file -p $BLOB_SHA   # → raw file content

# Inspect the size (in bytes)
git cat-file -s $BLOB_SHA   # → size in bytes
```

**Find the root tree object:**

```bash
# The tree SHA is embedded in the commit object
git cat-file -p HEAD         # shows: tree <SHA>

TREE_SHA=$(git cat-file -p HEAD | grep '^tree' | awk '{print $2}')
echo "Root tree SHA: $TREE_SHA"

git cat-file -t $TREE_SHA   # → tree
git cat-file -p $TREE_SHA   # → mode + type + SHA + filename for each entry
```

**Inspect the commit object:**

```bash
git cat-file -t HEAD         # → commit
git cat-file -p HEAD         # → tree, parent, author, committer, message
```

Note all four fields in the commit object:
- `tree` — SHA of the root tree for this snapshot
- `parent` — SHA of the parent commit (none for the initial commit)
- `author` — name, email, Unix timestamp, timezone offset
- `committer` — can differ from author (e.g., after `git rebase`)

**Inspect the tag object:**

```bash
TAG_SHA=$(git rev-parse v1.0.0)
git cat-file -t $TAG_SHA    # → tag
git cat-file -p $TAG_SHA    # → object, type, tag, tagger, message
```

Note that the `object` field points to the commit SHA that the tag references, not to the tag object itself.

**Record your findings:** Fill in this table with the SHAs and sizes from your repo (they will differ from anyone else's since commits include timestamps):

| Object Type | SHA (first 8 chars) | Size (bytes) | Notes |
|-------------|---------------------|--------------|-------|
| blob | | | Content of src/app.py |
| tree | | | Root directory tree |
| commit | | | Latest commit |
| tag | | | v1.0.0 annotated tag |

---

### Step 3 — Manually Decode a Loose Object with Python/zlib

Git stores loose objects (objects not yet packed) as zlib-compressed files under `.git/objects/`. The raw file format is:

```
zlib_compress( "<type> <size>\0<content>" )
```

where `<type>` is `blob`, `tree`, `commit`, or `tag`; `<size>` is the byte length of `<content>`; and `\0` is a null byte separator.

```bash
# Find the path to a loose object (use the blob SHA from Step 2)
BLOB_SHA=$(git ls-tree HEAD src/app.py | awk '{print $3}')
OBJECT_PATH=".git/objects/${BLOB_SHA:0:2}/${BLOB_SHA:2}"
echo "Object file: $OBJECT_PATH"
ls -lh $OBJECT_PATH   # Note the compressed file size
```

Decode it with Python:

```python
python3 - << 'PYEOF'
import zlib, sys

blob_sha = sys.argv[1] if len(sys.argv) > 1 else "REPLACE_WITH_YOUR_BLOB_SHA"
path = f".git/objects/{blob_sha[:2]}/{blob_sha[2:]}"

with open(path, "rb") as f:
    compressed = f.read()

print(f"Compressed size: {len(compressed)} bytes")

raw = zlib.decompress(compressed)
print(f"Decompressed size: {len(raw)} bytes")

# The header is everything before the first null byte
null_pos = raw.index(b'\x00')
header = raw[:null_pos].decode("ascii")
content = raw[null_pos + 1:]

print(f"\nHeader: '{header}'")
obj_type, obj_size = header.split(" ")
print(f"Object type:   {obj_type}")
print(f"Declared size: {obj_size} bytes")
print(f"Actual size:   {len(content)} bytes")
print(f"\nContent preview (first 200 chars):")
print(content[:200].decode("utf-8", errors="replace"))
PYEOF
```

**What to observe:**
- The declared size in the header equals `git cat-file -s <sha>`.
- The compressed file on disk is smaller than the raw content (compression ratio).
- The object type string in the header matches `git cat-file -t <sha>`.
- The SHA-1 of the raw `<header>\0<content>` bytes equals the object SHA. Verify:

```python
python3 -c "
import zlib, hashlib
sha = 'REPLACE_WITH_YOUR_SHA'
path = f'.git/objects/{sha[:2]}/{sha[2:]}'
raw = zlib.decompress(open(path,'rb').read())
computed = hashlib.sha1(raw).hexdigest()
print(f'Computed SHA-1: {computed}')
print(f'Expected SHA-1: {sha}')
print(f'Match: {computed == sha}')
"
```

---

### Step 4 — Create Enough Commits to Trigger Pack File Creation

Git stores objects as loose files initially. It automatically creates pack files when the number of loose objects exceeds a threshold (default: 6700 objects, or when `git gc --auto` runs).

For this lab, we will trigger packing manually using `git gc`:

```bash
# First, check how many loose objects exist now
find .git/objects -type f | grep -v pack | grep -v info | wc -l

# Create additional commits to give the pack file interesting delta chains
for i in {1..10}; do
    # Modify the records.json file slightly each iteration
    python3 -c "
import json, random, string
random.seed($i * 100)
data = [{'id': j, 'key': ''.join(random.choices(string.ascii_lowercase, k=8)), 'value': random.randint(1,1000)} for j in range(50)]
print(json.dumps(data, indent=2))
" > data/records.json
    git add data/records.json
    git commit -m "Update records: batch $i"
done

# Now check how many objects exist
find .git/objects -type f | grep -v pack | grep -v info | wc -l

# Run git gc to force pack file creation
git gc --quiet

# Verify pack file was created
ls -lh .git/objects/pack/
```

After `git gc`, the `.git/objects/pack/` directory should contain:
- `.pack` file — the packed objects
- `.idx` file — the pack index for fast object lookup

---

### Step 5 — Inspect the Pack File with `git verify-pack -v`

```bash
PACK_FILE=$(ls .git/objects/pack/*.pack)
git verify-pack -v $PACK_FILE | head -50
```

The output format is:

```
<sha1> <type> <uncompressed-size> <compressed-size> <offset-in-pack>
```

For delta objects, a 6th column appears:

```
<sha1> <type> <size> <pack-size> <offset> <depth> <base-sha1>
```

**Exercises:**

```bash
# Sort by uncompressed size (largest objects first)
git verify-pack -v $PACK_FILE | grep -v "^non delta" | sort -k3 -rn | head -20

# Count delta objects vs. non-delta
git verify-pack -v $PACK_FILE | awk '
  /^[0-9a-f]{40} / {
    if (NF >= 6) delta++; else full++
  }
  END { print "Full objects:", full; print "Delta objects:", delta }
'

# Find the object with the deepest delta chain
git verify-pack -v $PACK_FILE | awk '
  NF >= 6 { if ($6+0 > max) { max=$6+0; sha=$1 } }
  END { print "Deepest delta:", max, "base SHA:", sha }
'
```

**What to record:** Which object has the deepest delta chain? Use `git cat-file` to identify what file this SHA corresponds to. It is most likely a version of `data/records.json` — the file that changed 10 times. Git chooses the most recent (or largest) version as the delta **base** and stores older versions as deltas against it, because older versions are accessed less frequently.

---

### Step 6 — Read the Pack Index Fan-Out Table with Python

Run `solution/read-pack-index.py` to examine the V2 pack index format:

```bash
IDX_FILE=$(ls .git/objects/pack/*.idx)
python3 solution/read-pack-index.py $IDX_FILE
```

This script reads the fan-out table, which is a 256-entry array. Entry `i` contains the number of objects whose first byte is less than or equal to `i`. This layout enables binary search: to find object `SHA`, read `fanout[SHA[0]-1]` and `fanout[SHA[0]]` to get the low and high search boundaries.

---

### Step 7 — Identify the Object with the Deepest Delta Chain

From Step 5, you identified the SHA with the deepest delta chain. Now find which file it represents:

```bash
DEEP_DELTA_SHA="<paste the SHA from Step 5>"

# Find which file this blob belongs to
git log --all --find-object=$DEEP_DELTA_SHA --diff-filter=A --name-only --format=""

# Or: look up the tree entries across all commits
git rev-list --all | while read commit; do
    result=$(git ls-tree -r $commit | grep $DEEP_DELTA_SHA)
    if [ -n "$result" ]; then
        echo "Commit: $commit"
        echo "  $result"
        break
    fi
done
```

**Why is this object the delta base?** Git selects delta bases using a heuristic that considers:
1. **Size**: Larger objects make better bases (more data to reference in deltas)
2. **Type**: Git prefers to use the same file type as base
3. **Recency heuristic**: More recent versions are bases; older versions are deltas (older = accessed less often = acceptable overhead to reconstruct)

This means reconstructing the oldest version of `records.json` requires applying the most delta operations. The newest version is the base and is stored in full.

---

### Step 8 — Repack and Compare Sizes

Run `solution/pack-analysis.sh` to capture the baseline size, repack with aggressive settings, and compare:

```bash
bash solution/pack-analysis.sh
```

This script:
1. Records the current pack file size
2. Runs `git repack -adf --window=50 --depth=20` for aggressive delta compression
3. Records the new pack file size
4. Calculates the reduction percentage

**Parameter meanings:**
- `--window=50`: Compare each object against the 50 most similar objects when finding a delta base (default: 10). Higher = better compression, slower repacking.
- `--depth=20`: Maximum delta chain depth (default: 50 for `git pack-objects`). Deeper chains = smaller pack, higher reconstruction cost for old objects.
- `-a`: Pack all objects (not just unreachable ones)
- `-d`: Delete loose objects after packing
- `-f`: Force repacking of already-packed objects

---

### Step 9 — Verification Checklist

Complete each of the following and record your answers:

- [ ] **Blob decode:** Running the Python zlib decode on your blob SHA shows a header matching `blob <N>` where N equals `git cat-file -s <sha>`. Record the exact header string from your repo: ________________
- [ ] **SHA verification:** The Python script that computes `sha1(header + \0 + content)` outputs `Match: True`. (If it outputs False, check your SHA copy — a truncated SHA will cause a file-not-found error, not a mismatch.)
- [ ] **All four object types:** You have run `git cat-file -t` on a blob, tree, commit, and tag SHA from your repo and received the correct type for each. Fill in the SHA table in Step 2.
- [ ] **Delta chain identified:** `git verify-pack -v` output shows at least 5 delta objects. You identified the file with the deepest delta chain and explained why it was chosen as the base.
- [ ] **Pack index fan-out:** `read-pack-index.py` produced output showing the fan-out table. The sum of all increments in the fan-out table equals the total number of objects in the pack. Verify: ________________
- [ ] **Repack comparison:** `pack-analysis.sh` shows the pack file size before and after repacking. Record: before ________ KB, after ________ KB, reduction ________%.

---

## Further Reading

- [Git Internals Book Chapter (Pro Git)](https://git-scm.com/book/en/v2/Git-Internals-Plumbing-and-Porcelain)
- [Pack format specification](https://github.com/git/git/blob/master/Documentation/gitformat-pack.txt)
- [Pack index format specification](https://github.com/git/git/blob/master/Documentation/gitformat-pack-idx.txt)
- [`git cat-file` man page](https://git-scm.com/docs/git-cat-file)
- [`git verify-pack` man page](https://git-scm.com/docs/git-verify-pack)
