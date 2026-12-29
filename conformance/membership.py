"""Bounded TK 1.5 membership model. Run with python3, no dependencies."""
from dataclasses import dataclass, replace
from itertools import permutations


@dataclass(frozen=True)
class State:
    owner: str = 'A'
    revision: int = 1
    active: frozenset = frozenset('ABCD')
    gone: frozenset = frozenset()

    def step(self, event):
        author, revision, owner, roster = event
        if revision == 0:  # verified, identity-bound departure
            if author not in self.active:
                return self
            return replace(self, owner='' if self.owner == author else self.owner,
                           active=self.active - {author}, gone=self.gone | {author})
        if not self.owner or self.owner != author or revision <= self.revision:
            return self
        # A transfer here includes the authenticated snapshot and valid proof.
        if owner not in roster or author not in roster:
            return self
        gone = self.gone | (self.active - set(roster))
        return State(owner if owner not in gone else '', revision,
                     frozenset(roster) - gone, gone)


def check():
    old = ('A', 2, 'A', 'ABCDE')
    transfer = ('A', 3, 'B', 'ABCDE')
    remove = ('B', 4, 'B', 'ABDE')
    leave = ('D', 0, '', '')
    expected = State('B', 4, frozenset('ABE'), frozenset('CD'))
    runs = 0
    for events in sorted(set(permutations([old, transfer, remove, leave, remove]))):
        state = State()
        # A future owner's update may arrive first. Fair repair must supply
        # missing dependencies and redeliver the current owner's snapshot.
        for event in (*events, transfer, remove, leave):
            before = state
            state = before.step(event)
            assert state.revision >= before.revision
            assert state.gone >= before.gone
            assert not state.gone & state.active
            assert not state.owner or state.owner in state.active
            assert state.step(event) == state
            assert state.step(('E', 99, 'E', 'ABCDE')) == state
        assert state == expected
        frozen = state.step(('B', 0, '', ''))
        assert not frozen.owner
        for event in (*events, ('A', 5, 'A', 'AE'), ('B', 5, 'A', 'ABDE')):
            assert frozen.step(event) == frozen
        assert frozen.step(('E', 0, '', '')).active == {'A'}
        runs += 1
    print(f'{runs} delivery schedules passed, including duplicates and repair')


if __name__ == '__main__':
    check()
