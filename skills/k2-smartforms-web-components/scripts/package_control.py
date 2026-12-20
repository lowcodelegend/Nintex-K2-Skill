"""Create reproducible control packages from a validated in-memory snapshot."""
import argparse
import hashlib
import io
import os
from pathlib import Path
import stat
import sys
import tempfile
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
from validate_web_component import _manifest, _source_files, _zip_files, validate_files


def _validate(files, tag=None):
    errors = validate_files(files, tag)
    if errors:
        raise ValueError("\n".join(e[:450] for e in errors[:40]))


def _prepare(target, data, temps):
    with tempfile.NamedTemporaryFile(dir=target.parent, prefix=".k2control-", delete=False) as tmp:
        temps.append(Path(tmp.name))
        tmp.write(data)
        tmp.flush()
        os.fsync(tmp.fileno())
        return temps[-1]


def package(source, output, force=False):
    if output.suffix.lower() != ".zip" or output.resolve().is_relative_to(source.resolve()):
        raise ValueError("Specify a .zip destination outside the source tree")
    sidecar = output.with_name(output.name + ".sha256")
    for target in (output, sidecar):
        if target.is_symlink() or (target.exists() and (not target.is_file() or
                getattr(target.lstat(), "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT)):
            raise ValueError("Expected a regular output file: " + str(target))
        if target.exists() and not force:
            raise ValueError("Output exists. Use -Force to replace: " + str(target))

    files = _source_files(source)
    _validate(files)
    with io.BytesIO() as buffer:
        with zipfile.ZipFile(buffer, "w") as archive:
            for name, data in sorted(files.items()):
                info = zipfile.ZipInfo(name, (2000, 1, 1, 0, 0, 0))
                info.create_system = 0
                info.external_attr = 0x20
                archive.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED)
        raw = buffer.getvalue()
    _validate(_zip_files(raw), _manifest(files)["tagName"])
    digest = hashlib.sha256(raw).hexdigest()
    checksum = (digest + "  " + output.name + "\r\n").encode("utf-8")

    # Publish only after both files have been staged on the destination volume.
    # On Windows rename fails if a competing writer created the file first.
    output.parent.mkdir(parents=True, exist_ok=True)
    temps = []
    try:
        candidate = _prepare(output, raw, temps)
        check = _prepare(sidecar, checksum, temps)
        if sidecar.exists() and sidecar.stat().st_size > 4096:
            raise ValueError("Existing checksum is unexpectedly large")
        old_checksum = sidecar.read_bytes() if sidecar.exists() else None
        publish = os.replace if force else os.rename
        publish(check, sidecar)
        try:
            publish(candidate, output)
        except OSError:
            if old_checksum is None:
                sidecar.unlink(missing_ok=True)
            else:
                os.replace(_prepare(sidecar, old_checksum, temps), sidecar)
            raise
    finally:
        for tmp in temps:
            tmp.unlink(missing_ok=True)
    return digest


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()
    try:
        sha = package(args.source, args.output, args.force)
        print("Packaged modern K2 Web Component:", args.output)
        print("SHA-256:", sha)
    except (OSError, ValueError, RuntimeError, EOFError, zipfile.BadZipFile) as error:
        print("ERROR:", error, file=sys.stderr)
        raise SystemExit(2)
