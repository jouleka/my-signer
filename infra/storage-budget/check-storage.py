#!/usr/bin/env python3
"""Check MySigner's allocated bytes on the shared containerd-backed Docker host."""
import hashlib
import json
import subprocess
from pathlib import Path

BUDGET = 781_026_918
BLOBS = Path("/var/lib/containerd/io.containerd.content.v1.content/blobs/sha256")

def output(*args):
    return subprocess.check_output(args, text=True).strip()

def local_content_bytes(digest, seen):
    path = BLOBS / digest.removeprefix("sha256:")
    if digest in seen or not path.is_file():
        return 0
    seen.add(digest)
    size = path.stat().st_blocks * 512
    # Follow locally present OCI indexes/manifests. Layer payloads are opaque.
    with path.open("rb") as stream:
        if stream.read(1) != b"{" or path.stat().st_size > 1024 * 1024:
            return size
    try:
        manifest = json.loads(path.read_bytes())
    except (UnicodeError, ValueError):
        return size
    if manifest.get("schemaVersion") == 2:
        children = manifest.get("manifests", []) + manifest.get("layers", [])
        if "config" in manifest:
            children.append(manifest["config"])
        size += sum(local_content_bytes(child["digest"], seen) for child in children)
    return size

def measure():
    images = set(output("docker", "image", "ls", "-aq", "--no-trunc", "--filter",
                        "reference=jurgenleka/my-signer:*").split())
    paths = [Path("/root/my-signer-db"), Path("/root/.kamal/apps/my-signer"),
             Path("/root/.kamal/my-signer-audit.log"), Path("/var/lib/docker/volumes/my_signer_storage")]
    paths.extend(Path("/root").glob("mysigner-recovery-*"))
    snapshots = set()
    for service in ("my-signer", "my-signer-db"):
        ids = output("docker", "ps", "-aq", "--no-trunc", "--filter", "label=service=" + service).split()
        for cid in ids:
            images.add(output("docker", "inspect", "--format", "{{.Image}}", cid))
            snapshots.update((cid, cid + "-init"))
            paths.append(Path("/var/lib/docker/containers") / cid)

    if not images:
        raise RuntimeError("Expected MySigner images on this host")
    seen = set()
    total = 0
    for image in images:
        descriptor, layers = output("docker", "image", "inspect", "--format",
                                    "{{.Descriptor.Digest}} {{json .RootFS.Layers}}", image).split(" ", 1)
        total += local_content_bytes(descriptor, seen)
        parent = None
        for layer in json.loads(layers):
            parent = layer if parent is None else "sha256:" + hashlib.sha256(f"{parent} {layer}".encode()).hexdigest()
            snapshots.add(parent)

    # A downloaded image can have content blobs without unpacked snapshots.
    present = {line.split()[0] for line in output("ctr", "-n", "moby", "snapshots", "ls").splitlines()[1:]}
    measured = sorted(snapshots & present)
    if measured:
        usage = output("ctr", "-n", "moby", "snapshots", "usage", "-b", *measured)
        total += sum(int(row.split()[1]) for row in usage.splitlines()[1:])
    allocated = output("du", "-sc", "-B1", *(str(p) for p in paths if p.exists()))
    return total + int(allocated.splitlines()[-1].split()[0])

if __name__ == "__main__":
    used = measure()
    print(f"MySigner uses {used} bytes of its {BUDGET}-byte storage budget", flush=True)
    raise SystemExit(used > BUDGET)
