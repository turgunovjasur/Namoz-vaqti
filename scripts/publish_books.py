"""Check the public book files and optionally publish the complete catalog to Yordamchi."""

import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path

CONTENT = Path(__file__).resolve().parents[1] / "shared/yordamchi_content"
BOOKS = CONTENT / "books/NasihatBooks"
PUBLIC = "/opt/namoz-vaqti/yordamchi/public"
HOST = "root@46.225.173.88"


def verified_files() -> dict[str, str]:
    catalog = json.loads((BOOKS / "catalog.json").read_bytes())
    manifest = json.loads((CONTENT / "manifest.json").read_bytes())
    if not isinstance(catalog, list):
        raise ValueError("catalog.json must contain a list")
    names = ["catalog.json"]
    identifiers = set()
    for book in catalog:
        identifier = book["id"]
        if not re.fullmatch(r"[a-z0-9_-]{1,200}", identifier) or identifier in identifiers:
            raise ValueError(f"Invalid or repeated book ID: {identifier!r}")
        identifiers.add(identifier)
        for field in ("title", "author", "translator", "description"):
            if not isinstance(book[field], str) or (field == "title" and not book[field]):
                raise ValueError(f"Invalid {field} for {identifier}")
        for field, suffix in (("pdf", "pdf"), ("corpus", "json")):
            name = book[field]
            if not re.fullmatch(rf"[a-z0-9_-]{{1,200}}\.{suffix}", name) or name in names:
                raise ValueError(f"Invalid or repeated filename: {name!r}")
            names.append(name)
    digests = {}
    for name in names:
        path = BOOKS / name
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        if path.is_symlink() or digest != manifest[f"books/NasihatBooks/{name}"]:
            raise ValueError(f"File does not match the reviewed manifest: {name}")
        digests[name] = digest
    for book in catalog:
        corpus = json.loads((BOOKS / book["corpus"]).read_bytes())
        if not corpus["passages"] or corpus.get("source_sha256") != digests[book["pdf"]]:
            raise ValueError(f"Corpus does not match the source PDF: {book['id']}")
    return digests


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--publish", action="store_true")
    parser.add_argument("--identity", type=Path, default=Path.home() / ".ssh/qa_assistant_deploy")
    args = parser.parse_args()
    digests = verified_files()
    print(f"Verified {len(digests)} public files.")
    if not args.publish:
        return

    options = ["-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes", "-i", str(args.identity)]
    ssh = ["ssh", *options, HOST]
    stage = subprocess.check_output([*ssh, f"cd {PUBLIC}/releases && mktemp -d book-XXXXXXXXXX"],
                                    text=True).strip()
    if not re.fullmatch(r"book-[A-Za-z0-9]{10}", stage):
        raise ValueError("Unexpected staging directory")
    remote = f"{PUBLIC}/releases/{stage}"
    subprocess.run(["scp", *options, *(str(BOOKS / name) for name in digests), f"{HOST}:{remote}/"], check=True)
    checksums = "".join(f"{digest}  {name}\n" for name, digest in digests.items())
    subprocess.run([*ssh, f"set -eu; cd {remote}; sha256sum --check --strict -; chmod 755 .; chmod 644 *; "
                          f"cd {PUBLIC}; ln -s releases/{stage} {stage}.link; mv -Tf {stage}.link current"],
                   input=checksums, text=True, check=True)
    print(f"Published {stage}.")


if __name__ == "__main__":
    main()
