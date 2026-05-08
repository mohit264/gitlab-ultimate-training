# M08 — Git Internals: Object Model, Pack Files & Delta Compression

**Track:** Advanced Enterprise | **Duration:** 90 min | **Level:** L4 — Expert

---

## Learning Objectives

By the end of this module you will be able to:

1. Name and describe the four Git object types (blob, tree, commit, tag) and their binary format.
2. Explain the content-addressable storage model and why SHA-1 (or SHA-256) guarantees object integrity.
3. Describe loose objects, when they are created, and how they are converted to pack files.
4. Explain delta compression in pack files: base objects, delta objects, delta chains, and the OFS_DELTA vs REF_DELTA formats.
5. Read and interpret the output of `git cat-file`, `git verify-pack`, and `git ls-files`.
6. Apply appropriate `git repack` strategies for small, medium, and large repositories.
7. Explain the pack index V2 format and how it enables O(log n) object lookup.

---

## 1. The Four Object Types

Git stores everything in the `.git/objects/` directory as content-addressed objects. There are exactly four object types:

```
┌──────────────────────────────────────────────────────────────────────────┐
│                         Git Object Types                                  │
│                                                                          │
│  BLOB                          TREE                                      │
│  ─────                         ────                                      │
│  Raw file content              Directory listing                         │
│  No filename, no permissions   Entries: (mode, name, SHA) per file       │
│  SHA = hash of content only    SHA = hash of all entries                 │
│  Two files with same content   One tree can reference other trees        │
│  share one blob object         (nested directories)                      │
│                                                                          │
│  COMMIT                        TAG (annotated)                           │
│  ──────                        ───────────────                           │
│  Points to a tree (root dir)   Points to any object (usually commit)    │
│  Lists parent commit SHA(s)    Has: tagger, date, message                │
│  Author, committer, date       SHA = hash of tag content                 │
│  Commit message                Useful for signed releases                │
│  SHA = hash of all fields      (git tag -a -s)                          │
└──────────────────────────────────────────────────────────────────────────┘
```

### Object Storage Format

Every object is stored as:
```
<type> SP <size> NUL <content>
```
Where `<type>` is `blob`, `tree`, `commit`, or `tag`, `<size>` is the byte count of `<content>`, and the whole thing is zlib-compressed. The SHA is computed from the **uncompressed** header+content string.

Example (blob):
```
"blob 13\0Hello, World!" 
│            │
│            └── 13 bytes of content
└── Object type header

SHA-1("blob 13\0Hello, World!") = 8ab686...
```

This means: two files with identical content produce identical SHAs and share one blob object. This is **deduplication by default**.

---

## 2. Loose Objects and Packing

### Loose Objects

When Git writes a new object (on commit, checkout, etc.), it first writes a **loose object**:
```
.git/objects/8a/b686eafeb1f44702738c8b0f24f2567c36da6d
              ^^  ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
              first 2 SHA chars = directory name
              remaining 38 chars = filename
```

Every loose object is a separate file. On a large repository, thousands of loose objects can appear rapidly (every `git commit` creates at least 1 commit + 1 tree + N new/modified blobs).

### Pack Files

To avoid millions of loose files (filesystem performance degrades), Git compresses multiple objects into a **pack file**:
```
.git/objects/pack/
  pack-4a5b6c...d7.pack   ← object data
  pack-4a5b6c...d7.idx    ← pack index (enables fast lookup)
  pack-4a5b6c...d7.bitmap ← reachability bitmap (optional, speeds up clone)
```

Pack files are created by:
- `git gc` (automatic garbage collection)
- `git repack`
- Git's automatic packing (triggered after ~6,700 loose objects)
- `git clone --local` (creates a pack of what was cloned)
- Gitaly's housekeeping (see M09)

### How Packing Works (Simplified)

1. Git collects all objects to pack
2. It sorts them by type, size, and name heuristics
3. For similar objects, it computes **deltas** (binary diffs)
4. It stores either the full object (base) or a delta + reference to base
5. The result is dramatically smaller than the sum of individual objects

---

## 3. Delta Compression

Delta compression is the key to pack file efficiency. Instead of storing 100 versions of a 1MB file, Git stores the base version once and the 99 subsequent versions as small deltas.

### Delta Encoding Format

A delta is a sequence of instructions to reconstruct a target object from a base object:

```
COPY src_offset src_length  ← Copy bytes from base object
ADD  data_length <data>     ← Insert new bytes not in base

Example: going from "Hello World" to "Hello Git World"
  COPY 0 6     → copies "Hello " from base
  ADD  4 "Git " → inserts "Git "
  COPY 6 5     → copies "World" from base
```

### Two Delta Reference Types

| Type | How It Works | Use Case |
|------|-------------|---------|
| `OFS_DELTA` | References base by negative offset within the same pack file | Most efficient — base is always in same pack |
| `REF_DELTA` | References base by SHA-1 hash | Used for thin packs (see below); requires base to be resolvable |

**OFS_DELTA** is preferred because the offset is a relative integer — no SHA lookup required. `REF_DELTA` is used in **thin packs** (packs that reference objects the receiver already has, used in `git fetch`).

### Delta Chains

Deltas can be chained: Object C is a delta from Object B, which is a delta from Object A (the base):

```
A (full base, 500KB)
└── B (delta from A, 1KB)
    └── C (delta from B, 0.5KB)
        └── D (delta from C, 0.2KB)
```

To reconstruct D:
1. Read A (full decompression)
2. Apply B's delta → reconstruct B
3. Apply C's delta → reconstruct C
4. Apply D's delta → reconstruct D

Chain depth is controlled by `git repack --depth=N`. Deeper chains = smaller pack but slower random access.

---

## 4. Pack Index V2 Format

The pack index (`.idx` file) enables O(log n) lookup of any SHA within a pack, without scanning the entire pack file.

### Pack Index V2 Structure

```
[Magic: \377tOc]           4 bytes
[Version: 2]               4 bytes (uint32 big-endian)
[Fan-out table]            256 × 4 bytes
  fan_out[n] = count of objects whose first SHA byte ≤ n
[Sorted SHA list]          N × 20 bytes (all SHA-1s, sorted)
[CRC32 table]              N × 4 bytes (CRC32 of packed object data)
[Offset table]             N × 4 bytes (pack offset, or flag for large offsets)
[Large offset table]       Variable (for offsets > 2GB)
[Pack SHA]                 20 bytes (SHA of the .pack file)
[Index SHA]                20 bytes (SHA of this .idx file)
```

### Lookup Process

To find object with SHA `abc123...`:
1. Look at `fan_out[0xa]` (first hex digit) → upper bound on position
2. Look at `fan_out[0x9]` → lower bound
3. Binary search within `[lower, upper]` range in the SHA list
4. Found at position `i` → read offset from `offset_table[i]`
5. Seek to that offset in the `.pack` file → read the object

This is O(log n) for the binary search, not O(n) linear scan.

---

## 5. Thin Packs

When you `git fetch`, Git doesn't send the entire pack. It sends a **thin pack** — a pack that may contain `REF_DELTA` objects that reference SHAs the client already has in their local repository.

```
Server knows client has: commit A, B, C
Client requests: commits D, E (new since last fetch)

Thin pack contents:
  commit-D (full object)
  commit-E (delta from commit-D if similar)
  blob-XYZ (delta from blob-ABC which client already has)
             ↑ REF_DELTA pointing to a SHA not in this pack
```

The client must resolve `REF_DELTA` objects by finding the base in their existing repository before the pack can be stored. Git calls this "fixing up" thin packs, done automatically by `index-pack` or `unpack-objects`.

---

## 6. Repack Strategies

`git repack` controls how objects are packed. Key parameters:

| Parameter | Default | Description |
|-----------|---------|-------------|
| `--window=N` | 10 | Compare each object against N candidates for delta base |
| `--depth=N` | 50 | Maximum delta chain depth |
| `--threads=N` | CPU count | Parallel delta computation threads |
| `-a` | — | Repack ALL objects (not just loose) |
| `-d` | — | Delete loose objects after packing |
| `-A` | — | Unpack .keep-flagged objects (don't include in repack) |
| `--write-bitmap-index` | — | Write reachability bitmap (speeds up clone/fetch) |

---

## 7. Pack Bitmaps

A reachability bitmap is a serialised bitfield where bit N represents whether object N (by pack order) is reachable from a given commit. With bitmaps, `git upload-pack` (serving a clone/fetch) can compute reachability for thousands of objects in microseconds instead of doing a full graph traversal.

GitLab's Gitaly enables `pack.writeBitmaps = true` on repositories by default. Without bitmaps, large repository clones can take significantly longer to serve.

---

## Knowledge Check Questions

**Q1 (L4):** Two developers, Alice and Bob, each create a file with identical content ("Hello World\n") in separate repositories. They both commit the file. Are the blob SHAs identical? Are the commit SHAs identical? Explain why or why not.

> **Answer:** The **blob SHAs are identical** — Git's blob hash is `SHA1("blob 12\0Hello World\n")`, which depends only on the content, not the filename, commit, author, or anything else. Two blobs with identical content always have the same SHA. The **commit SHAs are NOT identical** — a commit SHA is computed from the tree SHA, parent SHA(s), author name/email/timestamp, committer name/email/timestamp, and commit message. Alice and Bob have different author identities and different timestamps, so even if their tree structures were identical, the commit SHAs would differ.

**Q2 (L4):** You are inspecting a large repository's pack file with `git verify-pack -v`. You notice object `abc123` has type `OFS_DELTA` with depth 12. What does this mean in terms of read performance when reconstructing `abc123`, and what configuration would reduce this depth?

> **Answer:** Depth 12 means reconstructing `abc123` requires reading and applying 12 delta patches sequentially, starting from a base object. This is: (1) read base (full decompression), then (2-13) apply 12 delta instructions. Each delta application is a sequential read-then-transform. For random access reads (e.g., a single `git cat-file` or a GitLab file browser request), depth 12 is high and will result in slower reads than a shallower delta chain. The depth is controlled by `git repack --depth=N`. Setting `--depth=5` would cap chains at 5 levels, improving read performance at the cost of a slightly larger pack file (less delta compression). GitLab Gitaly's auto-repack uses tuned defaults but allows override via `[pack] depth` in the Gitaly config.

**Q3 (L4):** Explain why thin packs use `REF_DELTA` instead of `OFS_DELTA` even though `OFS_DELTA` is more efficient. What happens when Git receives a thin pack and how does it "fix it up"?

> **Answer:** `OFS_DELTA` uses a byte offset within the same `.pack` file to locate the base object. This requires the base to exist in the pack being sent. In a thin pack (used for `git fetch`), the server intentionally omits objects the client already has — those objects don't exist in the thin pack, so an OFS reference cannot point to them. `REF_DELTA` instead uses the base object's SHA-1, which the client can look up in its existing local object store. When Git receives a thin pack: (1) The pack is written to a temporary file. (2) `index-pack` processes it and resolves each `REF_DELTA` by looking up the referenced SHA in the existing object database. (3) The base object is copied into the pack. (4) `REF_DELTA` entries can optionally be converted to `OFS_DELTA` (since base is now in-pack). (5) The fully resolved pack replaces the thin pack. This is called "fixing up" the thin pack and happens automatically as part of `git fetch`.

**Q4 (L4):** A repository has grown to 50GB. `git gc --aggressive` was run and took 6 hours. The repository is now 40GB. What explains both the size before and after, and what is the risk of `--aggressive`?

> **Answer:** Before: The repository likely has many loose objects and poorly packed objects — large files stored multiple times without delta compression, or delta chains computed with insufficient window size. After: `--aggressive` uses `--window=250 --depth=250` (much higher than defaults of 10/50), finding more delta compression opportunities and reducing size significantly. The 20% reduction (10GB) came from finding better delta bases across a larger comparison window. Risk of `--aggressive`: (1) The repack is single-threaded and extremely CPU/memory intensive. (2) It recomputes ALL deltas from scratch — this is sometimes worse than a normal repack because it can create suboptimal delta bases at extreme depth. (3) For a 50GB repository, 6 hours of CPU usage on a production Gitaly node will cause degraded performance for all users during that period. Recommended alternative: use incremental repacks with moderate window sizes (`--window=50 --depth=20`) scheduled during low-traffic windows, with `--write-bitmap-index` to improve read performance.

**Q5 (L4):** You run `git verify-pack -v pack-abc.idx | sort -k 3 -n -r | head -5` and see these results:
```
a1b2c3 blob   15234567 4892134 123456
d4e5f6 blob   14891234 4701234 987654
...
```
Interpret each column and explain what this tells you about the repository's pack efficiency.

> **Answer:** The columns are: `<SHA>` `<type>` `<uncompressed size>` `<compressed size in pack>` `<pack file offset>`. Object `a1b2c3` is a blob (file content), 15,234,567 bytes uncompressed, stored as 4,892,134 bytes in the pack (about 32% compression ratio) at offset 123456. The compression ratio of ~68% is poor — this is typical of binary blobs (images, videos, compiled binaries) that don't compress well with zlib AND don't delta-compress well. If these are binary files that change frequently, they are the primary driver of repository bloat. The remediation is: (1) Move large binary assets to Git LFS (Large File Storage), which stores them outside the Git object database. (2) For video/image assets, consider an artifact registry instead of Git. (3) If they must be in Git, `git repack --window=0` (no delta computation) for binary file types may be faster since delta computation on incompressible files wastes CPU without benefit.

---

*See also:*
- *[01-object-inspection.sh](./examples/01-object-inspection.sh)*
- *[02-repack-strategy.sh](./examples/02-repack-strategy.sh)*

*Next module: [M09 — Gitaly Architecture](../m09-gitaly-architecture/README.md)*
