"""Exercise CPU implementations and export both faithful and faulty runs."""
import argparse
import ctypes
from datetime import timedelta
import json
import os
from pathlib import Path
import subprocess
import tempfile

import ml_dtypes
import numpy as np
import torch
import torch.distributed as dist
import torch.multiprocessing as mp

ROOT = Path(__file__).resolve().parents[1]
GOLDEN = ROOT / "examples/observations"


def tile(bad):
    planes = []
    for b in range(9):
        buf = (127 + ((torch.arange(512) >> b) & 1)).byte()
        # Interpret contiguous bytes as groups of rows, then undo the grouping.
        out = buf if bad else buf.view(32, 4, 4).transpose(0, 1)
        bits = out.reshape(-1).long() - 127
        if not ((bits == 0) | (bits == 1)).all():
            raise ValueError("probe range")
        planes.append(sum(v << k for k, v in enumerate(bits.tolist())))
    return dict(planes=planes)


def tensor(bad):
    buf = torch.tensor([99, 2, 5, 99, -3, 4, 99], dtype=torch.int64)
    keys = torch.as_strided(buf, (2, 2), (3, 1), storage_offset=1)
    query = torch.eye(2, dtype=buf.dtype)
    return dict(storage=buf.tolist(), output=(query @ (keys if bad else keys.T)).tolist())


def fp4(bad):
    x = np.arange(49, dtype=np.float32) / 8
    if bad:
        x = np.nextafter(x, np.float32(8))
    bits = np.stack([x, -x]).astype(ml_dtypes.float4_e2m1fn).view(np.uint8)
    return dict(positive=bits[0].tolist(), negative=bits[1].tolist())


def compiler(bad):
    prefix = subprocess.check_output(["lean", "--print-prefix"], cwd=ROOT, text=True).strip()
    with tempfile.TemporaryDirectory() as tmp:
        obj, lib = Path(tmp) / "half.o", Path(tmp) / "half.so"
        body = "x >> 1" if bad else "x / 2"
        subprocess.run([Path(prefix) / "bin/clang", "-O2", "-fPIC", "-x", "c", "-c",
                        "-o", obj, "-"], input=f"int half(int x) {{ return {body}; }}",
                       text=True, check=True)
        subprocess.run(["cc", "-shared", obj, "-o", lib], check=True)
        half = ctypes.CDLL(str(lib)).half
        half.argtypes = [ctypes.c_int]
        half.restype = ctypes.c_int
        return dict(observed=[half(x) for x in range(-128, 128)])


def attention(bad):
    first, second, cap = [[0, 4, True], [2, 7, False]], [[2, -2, True]], 2

    def state(chunk):
        x = torch.tensor(chunk, dtype=torch.float64)
        live = x[x[:, 2].bool()]
        peak = live[:, 0].max()
        weights = torch.exp2(live[:, 0] - peak + cap)
        return torch.stack([peak, weights.sum(), weights @ live[:, 1]])

    a, b = map(state, (first, second))
    peak = torch.maximum(a[0], b[0])
    joined = sum(chunk[1:] if bad else chunk[1:] * torch.exp2(chunk[0] - peak)
                 for chunk in (a, b))
    full = torch.cat([a, b, peak.reshape(1), joined])
    if not torch.equal(full.long().double(), full):
        raise ValueError("inexact result")
    a, b, joined = full.long().reshape(3, 3).tolist()
    return dict(cap=cap, first=first, second=second, a=a, b=b, joined=joined)


def pages(bad):
    table, pool = torch.tensor([0, 0]), torch.tensor([[11, 12], [0, 0]])
    before = dict(table=table.tolist(), pool=pool.tolist())
    owner, lane, value, spare = 0, 1, 99, 1
    current = table[owner].item()
    if not bad and (table == current).sum() > 1:
        pool[spare].copy_(pool[current])
        table[owner] = spare
    pool[table[owner], lane] = value
    return dict(before=before, write=[owner, lane, value, spare],
                after=dict(table=table.tolist(), pool=pool.tolist()))


def worker(rank, tmp):
    torch.set_num_threads(1)
    dist.init_process_group("gloo", init_method=(Path(tmp) / "group").as_uri(),
                            world_size=4, rank=rank, timeout=timedelta(seconds=45))
    try:
        x = torch.tensor([1, 2, 3, 2][rank], dtype=torch.int64)
        ref = x.clone()
        dist.all_reduce(ref)
        for stride in (1, 2):
            token, total = x.clone(), x.clone()
            history = [[token.item(), total.item()]]
            for step in range(3):
                nxt = torch.empty_like(token)
                req = dist.irecv(nxt, (rank + stride) % 4, tag=10 * stride + step)
                send = dist.isend(token, (rank - stride) % 4, tag=10 * stride + step)
                req.wait()
                send.wait()
                token = nxt
                total.add_(token)
                history.append([token.item(), total.item()])
            (Path(tmp) / f"{stride}-{rank}").write_text(json.dumps([history, ref.item()]))
    finally:
        dist.destroy_process_group()


def gather(tmp, stride):
    rows = [json.loads((Path(tmp) / f"{stride}-{rank}").read_text()) for rank in range(4)]
    tokens, totals = ([[run[k][j] for run, _ in rows] for k in range(4)] for j in (0, 1))
    return dict(inputs=tokens[0], tokens=tokens, totals=totals, reference=[v for _, v in rows])


def emit(out, lab, bad, data):
    name = lab + ("-bad" if bad else "") + ".json"
    blob = dict(schema="lean-ai-labs/cpu-v1", lab=lab, data=data)
    raw = (json.dumps(blob, sort_keys=True) + "\n").encode("ascii")
    if out is not None:
        with (out / name).open("xb") as stream:
            stream.write(raw)
    elif raw != (GOLDEN / name).read_bytes():
        raise ValueError(f"drift in {name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    if args.out:
        args.out.mkdir(parents=True, exist_ok=True)
    torch.set_num_threads(1)
    os.environ.setdefault("GLOO_SOCKET_IFNAME", "lo")
    probes = dict(MiniGPU=tile, MiniTensor=tensor, MiniFloat=fp4, MiniCompiler=compiler,
                  MiniAttention=attention, MiniKVCache=pages)
    with tempfile.TemporaryDirectory() as tmp:
        mp.spawn(worker, args=(tmp,), nprocs=4)
        for bad in (False, True):
            emit(args.out, "MiniCollectives", bad, gather(tmp, 1 + int(bad)))
            for name, probe in probes.items():
                emit(args.out, name, bad, probe(bad))
    print("14 CPU observations across seven labs, including four Gloo ranks.")


if __name__ == "__main__":
    main()
