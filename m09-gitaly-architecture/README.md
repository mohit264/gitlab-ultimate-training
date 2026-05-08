# M09 — Gitaly Architecture: gRPC, @hashed Storage & Push Request Flow

**Track:** Advanced Enterprise | **Duration:** 90 min | **Level:** L4 — Expert

---

## Learning Objectives

By the end of this module you will be able to:

1. Explain why NFS-based Git storage failed at GitLab scale and the specific failure modes.
2. Describe Gitaly's role as the sole filesystem owner for Git repository data.
3. Map a Git push request through the complete Gitaly service call chain.
4. Explain the `@hashed` storage layout and why it replaced namespace-based paths.
5. Describe the quarantine directory mechanism for atomic Git receives.
6. Explain server-side hooks and how Gitaly enforces pre-receive hooks (branch protection, push rules).
7. Read and interpret a basic `gitaly.toml` configuration file.

---

## 1. Why NFS Failed at GitLab Scale

Before Gitaly (introduced incrementally from GitLab 9.x, mandatory from GitLab 14.x), GitLab's Puma workers accessed Git repositories directly on disk, often via NFS shares in multi-node deployments.

### NFS Failure Modes at Scale

```
Legacy Architecture (before Gitaly):
                    
  Puma Node 1  ──┐
  Puma Node 2  ──┤──▶  NFS Mount ──▶  Git repos on disk
  Puma Node 3  ──┘
  
  Problem: Multiple processes from multiple nodes doing concurrent
  git operations on the same filesystem = race conditions
```

| Failure Mode | Description | Frequency at Scale |
|-------------|-------------|-------------------|
| **Stale file handles (ESTALE)** | NFS client caches file handles; when the server moves or recreates a file (e.g., during git pack), the client's handle becomes stale | High — every GC/repack |
| **fcntl lock contention** | Git uses `fcntl` advisory locks for `.lock` files (e.g., `packed-refs.lock`). NFS lock semantics differ from POSIX semantics | Very high on busy repos |
| **Split-brain on crash** | If NFS client crashes mid-write, partial writes may leave the repository in an inconsistent state | Low frequency, catastrophic |
| **Latency amplification** | Network round-trips for every filesystem operation (open, read, write, stat, close) add up for Git's many small file operations | Constant — performance |
| **Thundering herd** | Multiple Puma workers doing `git status` or `git log` simultaneously on the same repo via NFS saturates network bandwidth | Common — degrades all repos |

GitLab's own postmortem analysis found that NFS was the root cause of a large proportion of their self-inflicted production incidents at scale. The decision to build Gitaly was driven by necessity, not preference.

---

## 2. Gitaly as Sole Filesystem Owner

The fundamental architectural principle of Gitaly:

> **No process other than Gitaly should ever touch the directory where Git repositories are stored.**

In practice, this means:
- Gitaly runs on nodes that have the repository storage directory (e.g., `/var/opt/gitlab/git-data/repositories/`)
- Puma (Rails), Workhorse, Sidekiq, and all other GitLab components access Git data **only** through Gitaly's gRPC API
- Direct filesystem access from Rails (which was the old architecture) is completely eliminated
- Even GitLab Shell (for SSH) proxies through Gitaly, not directly to disk

### Why This Matters

```
Old Architecture (concurrent filesystem access):
  Puma Worker 1: open("packed-refs")  →  NFS  →  disk
  Puma Worker 2: write("packed-refs.lock") → NFS → disk  ← RACE CONDITION
  
New Architecture (serialised through Gitaly):
  Puma Worker 1: gRPC.ListBranches() → Gitaly → disk (local)
  Puma Worker 2: gRPC.UpdateRef() → Gitaly → disk (local, with proper locking)
  
  Gitaly serialises concurrent requests. Local disk access has proper
  POSIX semantics. No NFS, no race conditions.
```

---

## 3. gRPC and Protocol Buffers

Gitaly exposes all its operations as gRPC services. The service definitions (proto files) are public:
https://gitlab.com/gitlab-org/gitaly/-/tree/master/proto

### Why gRPC?

| Property | HTTP/JSON (old Rails approach) | gRPC (Gitaly approach) |
|----------|-------------------------------|------------------------|
| Wire format | JSON (text, large) | Protocol Buffers (binary, compact) |
| Streaming | Difficult (chunked encoding) | First-class (server/client/bidirectional) |
| Type safety | None (string parsing) | Strongly typed schemas (.proto files) |
| Performance | High serialisation overhead | Low overhead, efficient binary |
| Language support | Universal | Good (Go, Ruby, Python, Java, etc.) |

### Key Gitaly Service Categories

| Service Group | Examples | Purpose |
|---------------|---------|---------|
| `CommitService` | `ListCommits`, `FindCommit`, `GetTreeEntries` | Read commit and tree data |
| `RepositoryService` | `CreateRepository`, `RemoveRepository`, `RepackFull` | Repository lifecycle |
| `RefService` | `ListBranches`, `ListTags`, `FindBranch`, `UpdateRef` | Branch and tag management |
| `SmartHTTPService` | `PostReceivePack`, `PostUploadPack` | Git protocol for HTTP |
| `SSHService` | `SSHReceivePack`, `SSHUploadPack` | Git protocol for SSH |
| `BlobService` | `GetBlob`, `GetBlobs`, `ListBlobs` | File content retrieval |
| `DiffService` | `CommitDiff`, `CommitDelta`, `RawDiff` | Diff computation |
| `OperationsService` | `UserMergeBranch`, `UserRebaseConfirmable`, `UserSquashCommit` | Write operations with hooks |
| `ConflictsService` | `ResolveConflicts` | Merge conflict resolution |
| `CleanupService` | `ApplyBfgObjectMapStream` | BFG cleanup |

---

## 4. The @hashed Storage Layout

In the old GitLab architecture, repositories were stored at a path derived from the namespace and project name:
```
# Old: path-based layout
/var/opt/gitlab/git-data/repositories/
  mygroup/
    myproject.git/
    another-project.git/
  anothergroup/
    yet-another.git/
```

**Problem:** Renaming a group or project required moving directories on disk (a slow filesystem operation) and updating references. A rename of a group with thousands of projects was a dangerous multi-minute operation.

### @hashed Layout

GitLab now stores repositories using a content-addressed, hash-based path:
```
/var/opt/gitlab/git-data/repositories/
  @hashed/
    ad/
      9c/
        ad9c5e3d9a7c6b1f2e8d4a5b6c7d8e9f0a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5.git/
    fe/
      dc/
        fedc...abc.git/
    @pools/
      (object pools for fork deduplication)
```

The directory structure is:
```
@hashed/<first-2-hex>/<next-2-hex>/<full-SHA256-of-project-id>.git
```

The hash is computed from the project's **internal database ID**, not its name. This means:
- Renaming a group or project does NOT move any files on disk
- The rename is purely a database operation (update the `namespaces` and `projects` tables)
- Gitaly doesn't need to know about namespace paths at all
- Disk layout is stable even during frequent renames

### Fork Deduplication via Object Pools

When a project is forked, the fork's repository does not contain its own copy of all objects from the original. Instead:
```
@hashed/
  ab/cd/original-project.git/       ← Full repository
  @pools/
    ab/cd/original-project-pool.git/ ← Object pool (superset of original)
  ef/gh/fork-project.git/           ← Fork (alternate ref points to pool)
```

The fork's `.git/objects/info/alternates` file points to the pool repository. Git's alternates mechanism means the fork can find any object from the original without copying it. New commits on the fork are stored only in the fork's `.git`. This is called **repository deduplication** or **object pool sharing**.

---

## 5. Git Push Request Flow Through Gitaly

A complete HTTP push flow:

```
  git push origin main
       │
       ▼ HTTPS to :443
  ┌─────────────────────────────────────────────────────────────────────┐
  │  NGINX                                                               │
  │  TLS termination, proxy to Workhorse                                 │
  └──────────────────────────────────┬──────────────────────────────────┘
                                     │
                                     ▼ HTTP to Workhorse :8181
  ┌─────────────────────────────────────────────────────────────────────┐
  │  GitLab Workhorse (Go)                                               │
  │  1. Auth check: GET /api/v4/internal/allowed? → Rails               │
  │  2. Rails responds with: allowed=true, gl_project_path, gl_id       │
  │  3. Workhorse streams pack data to Gitaly gRPC                      │
  └──────────────────────────────────┬──────────────────────────────────┘
                                     │ gRPC SmartHTTPService.PostReceivePack
                                     ▼
  ┌─────────────────────────────────────────────────────────────────────┐
  │  Gitaly                                                              │
  │                                                                      │
  │  1. Receive pack data stream from Workhorse                          │
  │  2. Write to QUARANTINE DIRECTORY (temporary, isolated)             │
  │     /var/opt/gitlab/git-data/repositories/@hashed/ab/cd/<SHA>.git/ │
  │     └── quarantine/                                                  │
  │           └── objects/ (new objects written here first)             │
  │                                                                      │
  │  3. Run PRE-RECEIVE HOOK                                             │
  │     hook reads quarantined objects (not yet visible in main repo)   │
  │     hook calls Rails API: POST /api/v4/internal/pre_receive         │
  │     Rails checks: branch protection, push rules, CODEOWNERS          │
  │     Rails returns: allowed=true/false                               │
  │                                                                      │
  │  If pre-receive allowed:                                             │
  │  4. Move quarantined objects into main object store (atomic rename) │
  │  5. Update refs (packed-refs or loose ref files)                    │
  │  6. Run POST-RECEIVE HOOK                                            │
  │     hook calls Rails: POST /api/v4/internal/post_receive            │
  │     Rails: trigger pipeline, update MR, index commits               │
  │                                                                      │
  │  If pre-receive denied:                                              │
  │  4. Delete quarantine directory (no impact on main repo)            │
  │  5. Return error to Workhorse → git client sees push rejection      │
  └─────────────────────────────────────────────────────────────────────┘
```

### The Quarantine Directory

The quarantine directory is crucial for atomicity. All new objects from a push are written to a temporary directory:
```
repository.git/
  objects/          ← Permanent object store (visible to all reads)
  quarantine/
    objects/        ← New objects from this push (not yet visible)
```

The pre-receive hook runs with the quarantine directory in `GIT_OBJECT_DIRECTORY`. This means:
- The hook can inspect the pushed objects (read the commits, blobs, trees)
- But the objects are NOT yet visible to other readers
- If the hook rejects the push, the quarantine directory is deleted → clean rollback
- If the hook accepts, objects are atomically moved into the main object store

This prevents a scenario where partial data is visible during a rejected push.

---

## 6. Server-Side Hooks

Gitaly runs three server-side hooks as part of every push:

| Hook | When | Purpose |
|------|------|---------|
| `pre-receive` | Before refs are updated | Check if push is allowed (branch protection, push rules, CODEOWNERS, signed commits) |
| `update` | For each ref being updated | Per-ref authorisation check |
| `post-receive` | After refs are updated | Trigger side effects (CI pipelines, notifications, index updates) |

Gitaly implements these hooks as Go binaries that call back to Rails via the internal GitLab API. The hooks run in the Gitaly process, not as external shell scripts.

### What Pre-Receive Can Enforce

- **Branch protection:** Is the user allowed to push directly to this branch?
- **Push rules:** Does the commit message match the required regex? Is the author's email verified? Are secret file patterns blocked?
- **Signed commits:** Are GPG-signed commits required?
- **CODEOWNERS:** (Note: CODEOWNERS enforcement happens at MR merge time, not push time)
- **File size limits:** Is any blob over the push size limit?
- **GitLFS push:** Are LFS pointers being pushed correctly?

---

## Knowledge Check Questions

**Q1 (L4):** Why does the quarantine directory provide stronger atomicity guarantees than a simple "write to the repository directly and rollback on pre-receive failure"?

> **Answer:** If objects were written directly to the main object store and then needed to be rolled back on pre-receive failure, the rollback would require: (1) identifying all newly written loose objects, (2) deleting them from the object store, and (3) handling the race condition where another read operation (e.g., `git clone`) might have already referenced those objects. The quarantine approach prevents all these issues by keeping new objects in a completely separate directory tree that is not part of the repository's `GIT_OBJECT_DIRECTORY`. No reader can see the quarantined objects. Rollback is a single `rm -rf` on the quarantine directory — no object identification needed, no race conditions. The "commit" is an atomic directory rename from quarantine into the main object store, which the kernel performs atomically.

**Q2 (L4):** Explain why the `@hashed` storage layout is superior to namespace-based paths for a SaaS platform with millions of repositories, specifically from the perspective of database schema and rename performance.

> **Answer:** With namespace-based paths (`/repositories/group/project.git`), renaming a group requires: (1) updating the database, (2) moving potentially thousands of directories on disk (a slow, error-prone filesystem operation), (3) updating all internal references to the old path. If this operation fails midway, the database and disk are inconsistent. With `@hashed` storage, the path is derived from the **immutable database primary key** (project ID). A rename is purely a database UPDATE statement — no filesystem operations. The Gitaly path lookup is always `@hashed/<SHA(project_id)>.git` regardless of the project's current name. This also means there are no filesystem path length limits related to deeply nested group names, and no symlinks or lookup tables needed.

**Q3 (L4):** A developer is trying to push a commit that violates a branch protection rule (direct push to main is blocked). Describe the complete request processing from `git push` to the rejection message, naming every component involved.

> **Answer:** (1) `git push` sends an HTTP POST to GitLab's push URL. (2) NGINX terminates TLS and proxies to Workhorse. (3) Workhorse calls Rails (`/api/v4/internal/allowed`) to get initial authorisation. (4) Workhorse streams pack data to Gitaly via `SmartHTTPService.PostReceivePack`. (5) Gitaly writes pack objects to the quarantine directory. (6) Gitaly runs the pre-receive hook (a Go binary). (7) The pre-receive hook calls Rails via `/api/v4/internal/pre_receive` with the proposed ref update (old-SHA, new-SHA, ref-name). (8) Rails checks branch protection: main branch has "No one" in the push access level, so direct push is denied. (9) Rails returns `{allowed: false, message: "You are not allowed to push code to protected branches"}`. (10) The pre-receive hook exits with a non-zero status. (11) Gitaly deletes the quarantine directory. (12) Gitaly returns a gRPC error to Workhorse. (13) Workhorse returns HTTP 403 with the rejection message. (14) Git client displays "remote: You are not allowed to push code to protected branches" and exits non-zero.

**Q4 (L4):** What is a Gitaly "alternate" object store and how does it enable fork deduplication? What are the failure modes if the pool repository becomes unavailable?

> **Answer:** Git's "alternates" mechanism allows a repository to reference a second object store. In Gitaly's fork deduplication: the original project's objects are packed into an "object pool" (`@pools/...`). The fork's `objects/info/alternates` file contains the path to the pool. When any Git operation in the fork needs an object, Git first checks the fork's own object store, then falls back to the alternates. The fork only stores objects that are unique to the fork (new commits, modified blobs). Failure modes: (1) If the pool repository is deleted or moves, all forks that depend on it will be broken — any `git log`, `git checkout`, or `git push` that needs a pooled object will fail with "object not found". (2) If the pool is corrupted, it corrupts all dependent forks. (3) Migration/rename of the pool requires updating alternates in all dependent repos. GitLab maintains the pool lifecycle and prevents pool deletion while forks exist.

**Q5 (L3):** A GitLab administrator notices that Gitaly is consuming high CPU during business hours, and `git verify-pack` shows most objects are at delta depth 40+. What is the likely root cause and the remediation?

> **Answer:** Deep delta chains (depth 40+) mean that object reconstruction requires reading and applying many sequential deltas. For common operations like file browsing, `git log`, or CI checkout, every object access at depth N requires N decompression+delta-application operations. Under high concurrency (many CI jobs checking out code simultaneously), this translates to high CPU usage. The root cause is that the repository was packed with high `--depth` (e.g., from `git gc --aggressive` which uses `--depth=250`) optimising for pack file size at the expense of read performance. Remediation: (1) Repack with a lower depth: `git repack -a -d --window=50 --depth=20 --write-bitmap-index` (2) Add a reachability bitmap (`--write-bitmap-index`) — bitmaps dramatically accelerate operations that require reachability traversal (clone, fetch) by providing a precomputed bitfield. (3) For ongoing Gitaly configuration, set `[pack] depth = 20` in `gitaly.toml` to ensure future repacks use lower depth.

---

*See also: [01-gitaly-config.toml](./examples/01-gitaly-config.toml)*

*Next module: [M10 — Praefect HA](../m10-praefect-ha/README.md)*
