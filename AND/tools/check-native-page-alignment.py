#!/usr/bin/env python3
"""Fail when an APK/AAB/AAR contains a 64-bit ELF with incompatible LOAD alignment."""
import argparse
import json
from pathlib import Path
import struct
import sys
import zipfile


def inspect_library(name, data):
    if len(data) < 16 or data[:4] != b"\x7fELF":
        raise ValueError(f"{name}: not an ELF library")
    if data[4] != 2:
        return None  # 16 KB page-size checks apply to the 64-bit libraries.
    if len(data) < 64 or data[5] not in (1, 2):
        raise ValueError(f"{name}: invalid ELF header")
    endian = "<" if data[5] == 1 else ">"
    phoff = struct.unpack_from(endian + "Q", data, 32)[0]
    phsize, phnum = struct.unpack_from(endian + "HH", data, 54)
    if phsize < 56 or phoff + phsize * phnum > len(data):
        raise ValueError(f"{name}: invalid program-header table")
    segments = []
    for index in range(phnum):
        kind, _, offset, address, _, _, _, alignment = struct.unpack_from(
            endian + "IIQQQQQQ", data, phoff + index * phsize
        )
        if kind == 1:  # PT_LOAD
            segments.append({
                "alignment": alignment,
                "compatible": alignment >= 16384 and offset % 16384 == address % 16384,
            })
    return {"library": name, "segments": segments,
            "compatible": bool(segments) and all(s["compatible"] for s in segments)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifact", type=Path, help="APK, AAB or AAR archive")
    args = parser.parse_args()
    libraries = []
    try:
        with zipfile.ZipFile(args.artifact) as archive:
            for name in sorted(archive.namelist()):
                if name.endswith(".so"):
                    result = inspect_library(name, archive.read(name))
                    if result is not None:
                        libraries.append(result)
    except (OSError, ValueError, struct.error, zipfile.BadZipFile) as error:
        parser.exit(2, str(error) + "\n")
    report = {"artifact": str(args.artifact), "checked64BitLibraries": len(libraries),
              "compatible": bool(libraries) and all(r["compatible"] for r in libraries),
              "libraries": libraries}
    print(json.dumps(report, indent=2))
    return 0 if report["compatible"] else 1


if __name__ == "__main__":
    sys.exit(main())
