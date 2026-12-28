#!/usr/bin/env python3
"""Collects the licences of everything in the Tor part (app/tor) into
assets/licences/tor.txt, for the Licenses page. Run it after tool/build-tor.sh,
whenever Cargo.lock has changed."""
import collections, os, pathlib, re, subprocess
MIT = (pathlib.Path(__file__).resolve().parent.parent.parent / 'LICENSE').read_text()
MIT = MIT[MIT.index('Permission is'):].strip()
app = pathlib.Path(__file__).resolve().parent.parent
own = app / 'build/olm-rustup/toolchains/stable-aarch64-apple-darwin/bin'
env = {**os.environ, 'CARGO_HOME': str(app / 'build/tor/cargo')}
if own.is_dir():
    env |= {'PATH': f"{own}:{env['PATH']}", 'RUSTUP_TOOLCHAIN': ''}
crates = set()
for target in ('aarch64-linux-android', 'armv7-linux-androideabi'):
    out = subprocess.run(['cargo', 'tree', '--offline', '--locked', '-e', 'normal', '--target', target,
                          '--prefix', 'none', '-f', '{p}|{l}'], cwd=app / 'tor', env=env, check=True,
                         capture_output=True, text=True).stdout
    for line in out.splitlines():
        crate, _, terms = line.replace(' (*)', '').partition('|')
        name, version = crate.split()[:2]
        if '(proc-macro)' not in crate and name != 'nudge_tor':
            crates.add((name, version[1:], terms))
source = next((app / 'build/tor/cargo/registry/src').iterdir())
texts, bare = collections.defaultdict(set), collections.defaultdict(set)
for name, version, terms in sorted(crates):
    files = sorted(f for f in (source / f'{name}-{version}').rglob('*')
                   if f.is_file() and re.match(r'(?i)(licen[sc]e|copying|notice|unlicense)', f.name)
                   and f.suffix not in ('.rs', '.py', '.json', '.html'))
    # Where there is a choice, MIT is the one that is taken.
    mit = [f for f in files if 'mit' in f.name.lower()]
    if mit and re.fullmatch(r'.*\bMIT\b.*', terms) and ' AND ' not in terms:
        files = mit
    for f in files:
        texts[f.read_text(errors='replace').strip()].add(name)
    if not files:
        bare[terms].add(name)
parts = [(names, text) for text, names in texts.items()]
# Some come without a file. Their terms are the usual ones, in full below.
apache = next(source.glob('rustls-0*/LICENSE-APACHE')).read_text().strip()
for terms, names in bare.items():
    who = {re.search(r'(?s)authors = \[(.*?)\]', (source / f'{n}-{v}/Cargo.toml').read_text())
           for n, v, _ in crates if n in names}
    who = sorted({a for m in who if m for a in re.findall(r'"([^"<]+?)\s*(?:<[^"]*)?"', m[1])})
    parts.append((names, f'{terms}\n\nBy {", ".join(who) or "its contributors"}. The source is at '
                  f'https://crates.io.\n\n' + (apache if 'Apache' in terms else MIT)))
parts.sort(key=lambda p: sorted(p[0]))
(app / 'assets/licences').mkdir(exist_ok=True)
(app / 'assets/licences/tor.txt').write_text(
    '\n\x1e\n'.join(' '.join(sorted(n)) + '\n' + t for n, t in parts) + '\n')
print(len(crates), 'parts,', len(parts), 'texts,', sum(map(len, bare.values())), 'without a file:',
      {k: len(v) for k, v in bare.items()})
