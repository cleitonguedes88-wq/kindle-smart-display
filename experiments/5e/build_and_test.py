"""Reproduce an unsigned, isolated 5E candidate from pinned experimental commits."""
import hashlib
import pathlib
import re
import shutil
import subprocess
import tempfile

ROOT = pathlib.Path.cwd()
BASE = "34e96bf3df7064215f7a9c6e8ded583d040bef12"
BASE_HASH = "d414a81f6dd5a5b46f44c64c4c41a6a1ff6095ff4facb8270354d9cad4a71eb2"
REFS = {
    "5a": "ad0dca7dde005acb65bb358d682bd5d49d0beca7",
    "5c": "16fd00cb521de34de770ac68873f08472d91840f",
    "5d": "ab9567bd3f41657091eaa8ef9cad351e2028069a",
}
PATCHES = {
    "5c": ["identity-refresh.patch", "recover-ip.patch", "scene-safety.patch",
           "scan-safety.patch", "confirm-ip.patch"],
    "5d": ["preferences.patch", "forecast-validation.patch", "preferences-status.patch",
           "alert-validation.patch"],
}
SOURCE = "ksd-main.lua"
REMOTE = "https://github.com/cleitonguedes88-wq/kindle-smart-display.git"

def run(*args, cwd=ROOT, **kwargs):
    return subprocess.run(args, cwd=cwd, check=True, **kwargs)

def checkout_files(ref, path):
    run("git", "fetch", "--depth=1", REMOTE, ref)
    assert run("git", "rev-parse", "FETCH_HEAD", stdout=subprocess.PIPE, text=True).stdout.strip() == ref
    path.mkdir()
    archive = run("git", "archive", ref, stdout=subprocess.PIPE).stdout
    run("tar", "-xf", "-", cwd=path, input=archive)

def merge(left, ancestor, right, out):
    result = run("git", "merge-file", "-p", str(left), str(ancestor), str(right),
                 stdout=subprocess.PIPE)
    out.write_bytes(result.stdout)

def replace_once(text, old, new):
    assert text.count(old) == 1, f"Unexpected integration anchor: {old}"
    return text.replace(old, new, 1)

def main():
    stable = (ROOT / SOURCE).read_bytes()
    assert hashlib.sha256(stable).hexdigest() == BASE_HASH
    with tempfile.TemporaryDirectory() as tmp:
        temp = pathlib.Path(tmp)
        roots = {}
        for phase, ref in REFS.items():
            roots[phase] = temp / phase
            checkout_files(ref, roots[phase])
            assert (roots[phase] / SOURCE).read_bytes() == stable
        # Build 5C and 5D independently, and run their original checks.
        for phase, patches in PATCHES.items():
            path = roots[phase]
            run("python3", f"experiments/{phase}/check_candidate.py", cwd=path)
            for name in patches:
                run("patch", "--batch", "--forward", "--fuzz=0", "-p1",
                    "-i", str(path / "experiments" / phase / name), cwd=path)
        basefile = temp / "base.lua"
        basefile.write_bytes(stable)
        combined = temp / "cd.lua"
        merge(roots["5c"] / SOURCE, basefile, roots["5d"] / SOURCE, combined)
        # 5A and 5D both modify the same footer line for different reasons.
        # Resolve only the version label explicitly before merging, then mark the result 5E.
        a = roots["5a"] / "experiments/5a/ksd-main.lua"
        normalized = temp / "a.lua"
        normalized.write_text(replace_once(a.read_text(), 'text("5A teste",', 'text("V1.3.0",'))
        merged = temp / "candidate.lua"
        merge(combined, basefile, normalized, merged)
        code = replace_once(merged.read_text(), 'text("V1.3.0",', 'text("5E teste",')
        code = replace_once(code, "experimento 5A (NAO PUBLICAR;", "experimento 5E (NAO PUBLICAR;")
        merged.write_text(code)
        run("luajit", "-b", str(merged), str(temp / "candidate.luac"))
        # Repeat 5A's regressions against the integrated candidate.
        # The existing painter test extracts only geometry/layout, so provide the
        # normal preference label as a stub; 5D independently tests all footer states.
        test_a = roots["5a"] / "experiments/5a/test.lua"
        run("luajit", str(test_a), cwd=roots["5a"])
        a.write_bytes(merged.read_bytes())
        test_a.write_text(replace_once(test_a.read_text(),
            '_weatherInterval=function()return 1800 end}',
            '_preferencesStatus=function()return "Preferências salvas automaticamente" end, _weatherInterval=function()return 1800 end}'))
        run("luajit", str(test_a), cwd=roots["5a"])
        # Run the unchanged extraction/test bodies on merged source. Skip only
        # their patch loop, because patches have already been applied.
        for phase in PATCHES:
            path = roots[phase]
            (path / SOURCE).write_bytes(merged.read_bytes())
            checker = path / "experiments" / phase / "check_candidate.py"
            script, count = re.subn(r"^    for name in \([^\n]+\):$",
                                     "    for name in ():", checker.read_text(), flags=re.M)
            assert count == 1
            integrated_checker = path / "integrated_check.py"
            integrated_checker.write_text(script)
            run("python3", str(integrated_checker), cwd=path)
        out = ROOT / "experiments/5e/UNSIGNED-candidate.lua"
        shutil.copyfile(merged, out)
        print("Integrated candidate SHA256:", hashlib.sha256(out.read_bytes()).hexdigest())
        print("Integrated candidate bytes:", out.stat().st_size)
    assert (ROOT / SOURCE).read_bytes() == stable

if __name__ == "__main__":
    main()
