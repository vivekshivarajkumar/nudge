"""Asks every question of a model on its own, several at once.

python3 each.py quantum-link.pv [seconds] [proverif]
"""
import re, subprocess, sys, tempfile, pathlib, concurrent.futures as cf, time

path, limit = pathlib.Path(sys.argv[1]), int(sys.argv[2]) if len(sys.argv) > 2 else 600
tool = sys.argv[3] if len(sys.argv) > 3 else 'proverif'
text = path.read_text()
asks = re.findall(r'^query .*?\.\n', text, flags=re.S | re.M)
rest = re.sub(r'^query .*?\.\n', '@@', text, flags=re.S | re.M)
folder = pathlib.Path(tempfile.mkdtemp())


def ask(i):
    f = folder / f'{i}.pv'
    parts = rest.split('@@')
    f.write_text(parts[0] + ''.join((asks[j] if j == i else '') + p for j, p in enumerate(parts[1:])))
    t = time.time()
    try:
        out = subprocess.run([tool, f], capture_output=True, text=True, timeout=limit).stdout
        said = re.findall(r'^RESULT (.*)$', out, flags=re.M) or [out[-400:]]
    except subprocess.TimeoutExpired:
        said = [f'no answer yet: {" ".join(asks[i].split())}']
    return f'{time.time() - t:5.0f} s  ' + '\n         '.join(said)


with cf.ThreadPoolExecutor(5) as pool:
    for line in pool.map(ask, range(len(asks))):
        print(line, flush=True)
