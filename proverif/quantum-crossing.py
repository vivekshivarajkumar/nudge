"""Turning Keys, post-quantum draft: when starts between two members cross.

L has the smaller ID, H the larger. Both may start at any moment, and somebody
else may send each of them starts in the name of the other. Packets arrive in
any order. A start is repeated until it is answered, so none is lost for good.
This goes through every state that can be reached, and looks at those where
nothing is left to happen: do both use the same start, one that was real?

The rules of the draft:
1. Every start that arrives is answered with a check, and stays pending beside
   others and beside a start of one's own, until its turn makes it certain.
2. Whoever has a certain start does not answer new ones.
3. If two starts become certain, the one that the smaller ID made is used.

With "first" as an argument, rule 3 is "the first that becomes certain stays".

python3 quantum-crossing.py [first]
"""
import sys

FIRST = 'first' in sys.argv
REAL = {'L': 'l', 'H': 'h'}
FORGED = {'L': ('x', 'y'), 'H': ('v', 'w')}  # in the name of the other one
OTHER = {'L': 'H', 'H': 'L'}
# A state: what was sent, and for both: started, pending, certain.
START = (frozenset(), (False, frozenset(), None), (False, frozenset(), None))


def better(now, new):
    if now is None:
        return new
    return now if FIRST or now == 'l' else new


def steps(state):
    sent, *both = state
    for i, me in enumerate('LH'):
        started, pending, certain = both[i]
        mine, theirs = REAL[me], REAL[OTHER[me]]

        def to(new, *packets):
            out = list(both)
            out[i] = new
            return (sent | set(packets), *out)

        if not started and certain is None:
            yield to((True, pending, certain), ('open', mine))
        for t in FORGED[me] + ((theirs,) if ('open', theirs) in sent else ()):
            if t not in pending and certain is None:
                yield to((started, pending | {t}, certain), ('check', t))
        # Only the owner of the ID can answer a check, so never for a forged one.
        if started and ('check', mine) in sent:
            yield to((started, pending, better(certain, mine)), ('turn', mine))
        if theirs in pending and ('turn', theirs) in sent:
            yield to((started, pending, better(certain, theirs)))


seen, todo, ends, bad = {START}, [START], 0, []
while todo:
    state = todo.pop()
    after = {s for s in steps(state)} - {state}
    # Nothing is left to happen, or only that somebody else forges more.
    if not after:
        ends += 1
        (_, _, l), (_, _, h) = state[1:]
        if l is None or l != h or l not in 'lh':
            bad.append(state)
    for s in after - seen:
        seen.add(s)
        todo.append(s)
print(f'{len(seen)} states, {ends} ends, {len(bad)} of them wrong')
for s in bad[:1]:
    print('for instance: L uses', s[1][2], 'and H uses', s[2][2])
