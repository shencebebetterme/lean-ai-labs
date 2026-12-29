"""Verify navigation targets and the bilingual examples as Lean source."""

import re
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main():
    libraries = sorted(path.stem for path in ROOT.glob("Mini*.lean"))
    docs = [ROOT] + [ROOT / name for name in libraries]
    for folder in [*docs, ROOT / "examples/observations"]:
        for name in (("README.md", "README.zh-CN.md") if folder in docs else ("README.md",)):
            path = folder / name
            for dest in re.findall(r"\]\(([^)]+)\)", path.read_text(encoding="utf-8")):
                if not dest.startswith(("https://", "#")):
                    target = (folder / dest.split("#", 1)[0]).resolve()
                    if not target.is_file() or not target.is_relative_to(ROOT):
                        raise ValueError(f"{path}: broken link to {dest}")

    chunks = []
    imports = []
    for library in libraries:
        def blocks(file):
            source = (ROOT / library / file).read_text(encoding="utf-8")
            return re.findall(r"```lean\n(.*?)\n```", source, flags=re.DOTALL)
        snippets = blocks("README.md")
        if not snippets or snippets != blocks("README.zh-CN.md"):
            raise ValueError(f"{library} requires matching bilingual examples")
        for block in snippets:
            directive, body = block.split("\n", 1)
            if directive != f"import {library}":
                raise ValueError(f"expected import for {library}")
            imports.append(directive)
            chunks.append(f"section\n{body}\nend")
    with tempfile.TemporaryDirectory(dir=ROOT / ".lake") as tmp:
        program = Path(tmp) / "Guides.lean"
        program.write_text("\n".join(imports + chunks) + "\n", encoding="utf-8")
        subprocess.run(["lake", "env", "lean", "-DwarningAsError=true", program],
                       check=True, cwd=ROOT)
    print(f"{len(docs) * 2 + 1} guides and {len(chunks)} bilingual Lean snippets OK")


if __name__ == "__main__":
    main()
