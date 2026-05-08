#!/usr/bin/env python3
"""
read-pack-index.py — Parse a Git V2 Pack Index File

Usage:
    python3 read-pack-index.py <path-to-.idx-file>

Example:
    IDX=$(ls .git/objects/pack/*.idx)
    python3 solution/read-pack-index.py $IDX

This script reads the V2 pack index format and prints:
  1. Magic number and version verification
  2. The fan-out table (256 entries)
  3. Total object count
  4. A histogram of objects per first-byte prefix
  5. A demonstration of the O(log n) binary search principle

Git V2 Pack Index Format Reference:
  https://github.com/git/git/blob/master/Documentation/gitformat-pack-idx.txt

The pack index (.idx) file is a companion to the pack (.pack) file.
It provides fast lookup of a specific object SHA without scanning the full pack.

The key data structures are:
  1. Fan-out table  — 256 * 4 bytes — cumulative counts for binary search bounds
  2. SHA-1 table    — N * 20 bytes  — sorted list of all object SHAs
  3. CRC table      — N * 4 bytes   — CRC32 of the packed data for each object
  4. Offset table   — N * 4 bytes   — 32-bit file offsets into the .pack file
  5. Large offsets  — variable      — 64-bit offsets for objects at offset > 2GB
  6. Pack checksums — 40 bytes      — SHA-1 of pack file + SHA-1 of this idx file
"""

import struct
import sys
import os
from collections import Counter


# V2 pack index magic: the first 4 bytes are \xff\x74\x4f\x63
# This distinguishes V2 from V1 (V1 had no magic and started directly with the fan-out table)
V2_MAGIC = b'\xff\x74\x4f\x63'
V2_VERSION = 2

FANOUT_ENTRIES = 256
SHA1_SIZE = 20      # bytes per SHA-1 hash
CRC_SIZE = 4        # bytes per CRC32
OFFSET_SIZE = 4     # bytes per 32-bit offset
LARGE_OFFSET_SIZE = 8  # bytes per 64-bit large offset


def parse_pack_index(idx_path: str) -> dict:
    """
    Parse a V2 git pack index file and return its contents as a dict.

    The V2 format layout (all multi-byte integers are big-endian):
      Offset 0:     4 bytes — magic (\xff\x74\x4f\x63)
      Offset 4:     4 bytes — version (always 2 for V2)
      Offset 8:     1024 bytes — fan-out table (256 x 4-byte uint32)
      Offset 1032:  N*20 bytes — sorted SHA-1 hashes of all N objects
      Offset 1032+N*20: N*4 bytes — CRC32 values
      Offset 1032+N*24: N*4 bytes — 32-bit pack offsets
      (variable)    M*8 bytes — 64-bit large offsets (only for objects > 2^31 bytes into pack)
      (last 40 bytes): pack SHA-1 (20) + index SHA-1 (20)
    """
    result = {
        "path": idx_path,
        "size_bytes": os.path.getsize(idx_path),
    }

    with open(idx_path, "rb") as f:
        data = f.read()

    offset = 0

    # ── Magic and version ──────────────────────────────────────────────────────
    magic = data[offset:offset + 4]
    if magic != V2_MAGIC:
        raise ValueError(
            f"Not a V2 pack index. Magic bytes: {magic.hex()} "
            f"(expected {V2_MAGIC.hex()}). "
            "This may be a V1 index (Git < 1.6) — not supported by this script."
        )
    offset += 4

    version = struct.unpack(">I", data[offset:offset + 4])[0]
    if version != V2_VERSION:
        raise ValueError(f"Unexpected version: {version} (expected {V2_VERSION})")
    offset += 4

    result["version"] = version

    # ── Fan-out table ──────────────────────────────────────────────────────────
    # The fan-out table has 256 entries. Entry i contains the total count of
    # objects whose SHA-1 begins with a byte value <= i.
    #
    # To find all objects starting with byte value B:
    #   start_index = fanout[B-1]  (0 if B == 0)
    #   end_index   = fanout[B]
    #   count       = end_index - start_index
    #
    # This gives you the [start, end) range to binary search within the SHA table.
    # Binary search within this range gives O(log(count)) for the specific object.
    # Without the fan-out table, you'd binary search all N objects: O(log N).
    # With the fan-out table, you binary search only N/256 objects on average.

    fanout = []
    for i in range(FANOUT_ENTRIES):
        entry = struct.unpack(">I", data[offset:offset + 4])[0]
        fanout.append(entry)
        offset += 4

    result["fanout"] = fanout

    # The last entry in the fan-out table is the total object count
    total_objects = fanout[255]
    result["total_objects"] = total_objects

    # ── SHA-1 table ────────────────────────────────────────────────────────────
    # N * 20 bytes of SHA-1 hashes, sorted in ascending order.
    # Sorted order is required for binary search to work.

    shas = []
    for i in range(total_objects):
        sha_bytes = data[offset:offset + SHA1_SIZE]
        shas.append(sha_bytes.hex())
        offset += SHA1_SIZE

    result["shas"] = shas
    result["sha_table_offset"] = 8 + FANOUT_ENTRIES * 4  # for reference

    # ── CRC32 table ────────────────────────────────────────────────────────────
    # CRC32 checksum of the packed data for each object.
    # Used by 'git verify-pack' to check pack integrity without unpacking.

    crcs = []
    for i in range(total_objects):
        crc = struct.unpack(">I", data[offset:offset + CRC_SIZE])[0]
        crcs.append(crc)
        offset += CRC_SIZE

    result["crcs"] = crcs

    # ── 32-bit Offset table ────────────────────────────────────────────────────
    # 4-byte offsets into the .pack file for each object.
    # If the MSB (bit 31) is set, the remaining 31 bits are an index into the
    # large offsets table (for pack files > 2GB).
    # Most pack files never reach 2GB, so large offsets are rare.

    offsets = []
    large_offset_indices = []
    for i in range(total_objects):
        raw_offset = struct.unpack(">I", data[offset:offset + OFFSET_SIZE])[0]
        if raw_offset & 0x80000000:
            # MSB set: this is an index into the large offset table
            large_offset_indices.append((i, raw_offset & 0x7FFFFFFF))
            offsets.append(None)  # placeholder
        else:
            offsets.append(raw_offset)
        offset += OFFSET_SIZE

    result["offsets"] = offsets
    result["has_large_offsets"] = len(large_offset_indices) > 0

    return result


def print_fanout_table(fanout: list[int], total: int, verbose: bool = False) -> None:
    """Print the fan-out table with per-bucket counts and histogram."""

    print(f"\n{'─'*70}")
    print(f"{'Fan-Out Table':^70}")
    print(f"{'─'*70}")
    print(f"{'Byte':>6} {'Cumulative':>12} {'This bucket':>12} {'Histogram':<40}")
    print(f"{'─'*70}")

    max_count = 0
    bucket_counts = []
    for i in range(256):
        prev = fanout[i - 1] if i > 0 else 0
        count = fanout[i] - prev
        bucket_counts.append(count)
        if count > max_count:
            max_count = count

    for i, count in enumerate(bucket_counts):
        if count == 0 and not verbose:
            continue  # Skip empty buckets in non-verbose mode
        bar_len = int((count / max_count) * 40) if max_count > 0 else 0
        bar = "█" * bar_len
        print(f"  0x{i:02x} {fanout[i]:>12,} {count:>12,}  {bar}")

    print(f"{'─'*70}")
    print(f"  Total objects: {total:,}")


def demonstrate_binary_search(fanout: list[int], shas: list[str], target_sha: str) -> None:
    """
    Show how the fan-out table enables O(log n/256) binary search for a SHA.
    """
    first_byte = int(target_sha[:2], 16)

    lo = fanout[first_byte - 1] if first_byte > 0 else 0
    hi = fanout[first_byte]
    search_range = hi - lo

    print(f"\n{'─'*60}")
    print("Binary Search Demonstration")
    print(f"{'─'*60}")
    print(f"Target SHA:        {target_sha}")
    print(f"First byte (0x{first_byte:02x}): decimal {first_byte}")
    print(f"Fan-out[0x{first_byte-1:02x}]:   {fanout[first_byte-1] if first_byte > 0 else 0}")
    print(f"Fan-out[0x{first_byte:02x}]:   {fanout[first_byte]}")
    print(f"Search range:      [{lo}, {hi}) — {search_range} objects to binary search")
    print(f"Total objects:     {len(shas)}")
    if len(shas) > 0:
        print(f"Speedup factor:    {len(shas) / max(search_range, 1):.1f}x fewer comparisons")

    # Simulate the binary search
    found_idx = None
    comparisons = 0
    low, high = lo, hi - 1
    while low <= high:
        mid = (low + high) // 2
        comparisons += 1
        if shas[mid] == target_sha:
            found_idx = mid
            break
        elif shas[mid] < target_sha:
            low = mid + 1
        else:
            high = mid - 1

    if found_idx is not None:
        print(f"Found at index:    {found_idx} (after {comparisons} comparison(s))")
    else:
        print(f"Not found (after {comparisons} comparison(s) — target was first SHA shown)")


def main():
    if len(sys.argv) < 2:
        print(f"Usage: {sys.argv[0]} <path-to-.idx-file>")
        print(f"\nExample:")
        print(f"  IDX=$(ls .git/objects/pack/*.idx 2>/dev/null | head -1)")
        print(f"  python3 {sys.argv[0]} $IDX")
        sys.exit(1)

    idx_path = sys.argv[1]
    verbose = "--verbose" in sys.argv or "-v" in sys.argv

    if not os.path.exists(idx_path):
        print(f"ERROR: File not found: {idx_path}")
        sys.exit(1)

    print(f"\nParsing pack index: {idx_path}")
    print(f"File size: {os.path.getsize(idx_path):,} bytes")

    idx = parse_pack_index(idx_path)

    print(f"\nVersion: {idx['version']} (V2 format)")
    print(f"Total objects: {idx['total_objects']:,}")
    print(f"Has large offsets (>2GB pack): {idx['has_large_offsets']}")

    print_fanout_table(idx["fanout"], idx["total_objects"], verbose=verbose)

    # Compute histogram of objects per first-byte prefix
    first_byte_counts = Counter(sha[:2] for sha in idx["shas"])
    print(f"\nFirst-byte prefix distribution:")
    print(f"  Unique prefixes: {len(first_byte_counts)}/256")
    print(f"  Average objects per prefix: {idx['total_objects'] / 256:.2f}")
    if first_byte_counts:
        most_common = first_byte_counts.most_common(5)
        print(f"  Most common prefixes: {', '.join(f'0x{p} ({c})' for p, c in most_common)}")

    # Show the first few SHAs
    if idx["shas"]:
        print(f"\nFirst 5 object SHAs (sorted):")
        for i, sha in enumerate(idx["shas"][:5]):
            print(f"  [{i:4d}] {sha}  offset={idx['offsets'][i]}")
        if len(idx["shas"]) > 5:
            print(f"  ... ({len(idx['shas']) - 5} more)")

        # Demonstrate binary search using the first SHA as target
        demonstrate_binary_search(idx["fanout"], idx["shas"], idx["shas"][0])

    print(f"\nKey takeaway:")
    print(f"  Without the fan-out table: O(log {idx['total_objects']}) = "
          f"{idx['total_objects'].bit_length()} comparisons worst case")
    avg_range = idx['total_objects'] // 256 if idx['total_objects'] > 0 else 1
    print(f"  With the fan-out table:    O(log {avg_range}) ≈ "
          f"{max(avg_range, 1).bit_length()} comparisons on average per first-byte bucket")
    print(f"  The fan-out table gives ~256x speedup for large packs.")


if __name__ == "__main__":
    main()
