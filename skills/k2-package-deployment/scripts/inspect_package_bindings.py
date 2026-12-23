"""List values in a local K2 package that may tie it to its source environment. Reads only; never prints secrets."""
import argparse
import collections
import io
import re
import sys
import zipfile

PART_LIMIT = 64 * 1024 * 1024
TOTAL_LIMIT = 512 * 1024 * 1024
DEPTH_LIMIT = 3
STANDARD_HOSTS = {"www.w3.org", "schemas.k2.com", "schemas.microsoft.com", "schemas.xmlsoap.org",
                  "schemas.openxmlformats.org", "tempuri.org"}
URL = re.compile(r"https?://(?:[^\s/\"'<>@\\]*@)?([A-Za-z0-9.\-]+(?::\d+)?)")
HOST = re.compile(r"\b(?:Host|Server|Data Source)=([A-Za-z0-9_.\-\\,]+)")
SECRET = re.compile(r"(?i)(?<![A-Za-z])Password=[^;\"'<\s&]")


def texts(data):
    """The part as single-byte text and, where it looks like UTF-16, decoded both ways round."""
    yield data.decode("latin-1")
    if data[:4000].count(0) > len(data[:4000]) // 5 or b"h\0t\0t\0p\0" in data:
        yield data.decode("utf-16-le", "ignore")
        yield data[1:].decode("utf-16-le", "ignore")


def parts(archive, prefix="", depth=0, used=None):
    used = used if used is not None else [0]
    for info in archive.infolist():
        if info.is_dir():
            continue
        used[0] += info.file_size
        if info.file_size > PART_LIMIT or used[0] > TOTAL_LIMIT:
            raise ValueError("The archive is larger than this check supports.")
        data = archive.read(info)
        name = prefix + info.filename
        if depth < DEPTH_LIMIT and data[:4] == b"PK\x03\x04":
            with zipfile.ZipFile(io.BytesIO(data)) as inner:
                yield from parts(inner, name + "!", depth + 1, used)
        else:
            yield name, data


def inspect(path, labels=("K2", "K2SQL", "AAD"), forbid=()):
    identity = re.compile(r"(?<![\w:</])((?:%s):[A-Za-z0-9][\w.@\\\-]*)(?![\w.@\\\-]|\s*=)" % "|".join(map(re.escape, labels)), re.ASCII)
    found = collections.defaultdict(set)
    blocked = collections.defaultdict(set)
    with zipfile.ZipFile(path) as archive:
        for name, data in parts(archive):
            for text in texts(data):
                for host in URL.findall(text):
                    if host.split(":")[0].lower() not in STANDARD_HOSTS:
                        found["address", host.lower()].add(name)
                for value in identity.findall(text):
                    found["identity", value].add(name)
                for value in HOST.findall(text):
                    found["host value", value].add(name)
                if SECRET.search(text):
                    found["secret", "a password value (not shown)"].add(name)
                lowered = text.lower()
                for value in forbid:
                    if value.lower() in lowered:
                        blocked[value].add(name)
    return found, blocked


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package")
    parser.add_argument("--forbid", action="append", default=[], metavar="TEXT", help="exit 1 while any part contains TEXT")
    parser.add_argument("--label", action="append", metavar="LABEL", help="security label to look for (default K2, K2SQL, AAD)")
    parser.add_argument("--parts", action="store_true", help="name every package part")
    options = parser.parse_args()
    if any(not value.strip() for value in options.forbid + (options.label or [])):
        parser.error("Empty text is not allowed.")
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    try:
        found, blocked = inspect(options.package, options.label or ("K2", "K2SQL", "AAD"), options.forbid)
    except (OSError, ValueError, zipfile.BadZipFile) as error:
        print("ERROR: %s" % error, file=sys.stderr)
        return 2
    for (kind, value), names in sorted(found.items()):
        print("%-10s  %s  in %d part(s)" % (kind, value, len(names)))
        if options.parts:
            for name in sorted(names):
                print("              " + name)
    if not found:
        print("No addresses, identities or host values found.")
    for value, names in sorted(blocked.items()):
        print("FORBIDDEN   %s  in %d part(s)" % (value, len(names)))
        for name in sorted(names):
            print("              " + name)
    return 1 if blocked else 0


if __name__ == "__main__":
    sys.exit(main())
