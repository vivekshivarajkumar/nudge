"""What a thief can work out who copies everything a phone has and then listens.

Goes through one conversation of the post-quantum version: the start, the check,
and then turns back and forth. The thief sees every packet from the beginning,
has a quantum computer, and copies all of A at one moment. The program works out
everything that follows from that, until nothing new is found, and says which
messages are in it.

It is exact for this one conversation and for a thief who only listens. It does
not try attackers who change packets: quantum-recovery.pv has those, until the
copy, and any number of conversations.

Run:  python3 quantum-recovery.py          both sides write
      python3 quantum-recovery.py silent   A only reads, and never answers
"""
import sys

# Terms are tuples: ('ss', sk, r) is what X-Wing gives both sides.
pk = lambda sk: ('pk', sk)
ct = lambda sk, r: ('ct', sk, r)
ss = lambda sk, r: ('ss', sk, r)
kdf = lambda label, *parts: ('kdf', label, *parts)
lock = lambda key, *inside: ('lock', key, *inside)


def makes(term, known):
    """Whether it can be put together from what is known."""
    if term in known:
        return True
    kind, *parts = term
    if kind == 'kdf':
        return all(makes(p, known) for p in parts[1:])
    if kind == 'pk':
        return makes(parts[0], known)
    if kind == 'ss':  # with the secret key and the answer, or with the coins
        sk, r = parts
        return (makes(sk, known) and makes(ct(sk, r), known)
                or makes(('r', r), known) and makes(pk(sk), known))
    if kind in ('ct', 'lock'):
        return False if kind == 'ct' else all(makes(p, known) for p in parts)
    return False


def learns(seen):
    known, waiting = set(), list(seen)
    known.update(t for t in waiting if t[0] != 'lock')
    locked = [t for t in waiting if t[0] == 'lock']
    more = True
    while more:
        more = False
        for t in locked[:]:
            if makes(t[1], known):
                locked.remove(t)
                more = True
                for inside in t[2:]:
                    (locked.append if inside[0] == 'lock' else known.add)(inside)
    return known


def talk(turns, copy_after, silent):
    """Returns what the thief knows and the messages in order."""
    sk = lambda n: ('sk', n)
    skw, sk0, s = sk('xw_A'), sk(0), ('secret', 's')
    seen, words = [pk(skw), pk(sk0)], []

    def say(key, head_key, head, who):
        n = len(words)
        text = ('word', n, who)
        words.append(text)
        # The chain moves on, and the key of this message is erased.
        seen.append(lock(head_key, *head))
        seen.append(lock(kdf('mk', key), text))
        return kdf('next', key)

    # The start by A. In a group, s is known to all members.
    start = lambda label: kdf(label, ss(sk0, 0), s)
    seen.append(ct(sk0, 0))
    root, heads = start('rk'), {'A': start('nhk a'), 'B': start('nhk b')}
    chain = say(start('ck'), start('hk'), [pk(sk(1)), pk(skw)], 'A')
    last = {'A': 1}  # the newest X-Wing key of each side
    # What each phone keeps, besides its lasting key and the link.
    keeps = {'A': [root, chain, heads['A'], heads['B'], sk(1)], 'B': []}
    n = 1
    for turn in range(1, turns):
        who, other = ('B', 'A') if turn % 2 else ('A', 'B')
        if silent and who == 'A' and turn > copy_after:
            break
        n += 1
        shared = [ss(sk(last[other]), n)]
        head = [pk(sk(n)), ct(sk(last[other]), n)]
        if turn == 1:  # with the check
            shared.append(ss(skw, 'check'))
            head.append(ct(skw, 'check'))
        old, root = root, None
        step = lambda label: kdf(label, old, *shared)
        root, key, heads_now = step('rk'), step('ck'), heads[who]
        heads = {**heads, who: step('nhk')}
        chain = say(key, heads_now, head, who)
        last[who] = n
        # The chain that was written with, the one that was heard, and the keys
        # for the headers. Both sides know them now.
        keeps[who] = [root, chain, heads['A'], heads['B'], heads_now, sk(n)]
        keeps[other] = [root, chain, heads['A'], heads['B'], heads_now,
                        sk(last[other])]
        if turn == copy_after:
            seen += [skw, s, *keeps['A']]
        if silent and turn >= copy_after and who == 'B':
            for _ in range(3):  # nobody answers, so it is the same chain
                chain = say(chain, heads_now, head, who)
    return learns(seen), words


def show(copy_after, turns, silent):
    known, words = talk(turns, copy_after, silent)
    row = []
    for text in words:
        _, n, who = text
        row.append(f'{who}{n}{" READ" if text in known else ""}')
    print(f'copied after turn {copy_after}: ' + ', '.join(row))
    return [w[1] for w in words if w in known]


if __name__ == '__main__':
    silent = 'silent' in sys.argv
    ok = True
    for copy_after in range(1, 8):
        read = show(copy_after, copy_after + 6, silent)
        # After a copy the next answer of B may be readable, as it is made for a
        # key that was copied. Nothing before, and nothing after that.
        ok &= set(read) <= {copy_after + 1}
    if not silent:
        print('Nothing from before the copy, and nothing after one exchange:', ok)
        sys.exit(not ok)
