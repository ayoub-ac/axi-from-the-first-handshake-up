"""deadlock.py - tries every order of events in a crossbar with buffers: python tools/deadlock.py [who asks whom]
"AB BA" (the default) means: master 0 reads from slave A and then from B, master 1 from B and then from A, all with one ID."""
import collections
import json
import os
import sys


# [model
def events(plan, state, one_slave):
    """All events that are possible now: (text, next state)."""
    waiting, inside, offer, asked, got = state
    for m, targets in enumerate(plan):
        if asked[m] < len(targets):                       # the next request
            s = targets[asked[m]]
            if not one_slave or set(targets[got[m]:asked[m]]) <= {s}:
                yield (f"master {m} asks {s}", (waiting | {(m, asked[m])},
                       inside, offer, put(asked, m, asked[m] + 1), got))
    for m, k in waiting:                                  # an arbiter
        if not any(j < k and plan[m][j] == plan[m][k]
                   for n, j in waiting if n == m):
            s = plan[m][k]
            yield (f"{s} accepts master {m}", (waiting - {(m, k)},
                   put(inside, s, inside[s] + ((m, k),)), offer, asked, got))
    for s, queue in inside.items():
        if queue and offer[s] is None:                    # a slave answers
            yield (f"{s} offers data for master {queue[0][0]}", (waiting,
                   put(inside, s, queue[1:]), put(offer, s, queue[0]),
                   asked, got))
        if offer[s] and offer[s][1] == got[offer[s][0]]:  # in order: taken
            m = offer[s][0]
            yield (f"master {m} takes the data of {s}", (waiting, inside,
                   put(offer, s, None), asked, put(got, m, got[m] + 1)))
# ]model


class Fixed(dict):
    def __hash__(self):
        return hash(tuple(sorted(self.items(), key=str)))


def put(d, key, value):
    return Fixed({**d, key: value})


def begin(plan):
    slaves, masters = sorted(set("".join(plan))), range(len(plan))
    return (frozenset(), Fixed({s: () for s in slaves}), Fixed(dict.fromkeys(slaves)), Fixed(dict.fromkeys(masters, 0)), Fixed(dict.fromkeys(masters, 0)))


def finished(plan, state):
    return all(state[4][m] == len(targets) for m, targets in enumerate(plan))


def search(plan, one_slave):
    """Breadth first: the number of states, the stuck ones, and the shortest way into one of them."""
    first = begin(plan)
    came, line, stuck = {first: None}, collections.deque([first]), []
    while line:
        state = line.popleft()
        more = list(events(plan, state, one_slave))
        if not more and not finished(plan, state):
            stuck.append(state)
        for text, new in more:
            if new not in came:
                came[new] = (state, text)
                line.append(new)
    way, state = [], stuck[0] if stuck else first
    while came[state]:
        state, text = came[state]
        way.insert(0, text)
    return len(came), len(stuck), way


def chance(plan, state, known):
    """How often a run gets stuck if all possible events are equally likely."""
    if state not in known:
        more = [new for _, new in events(plan, state, False)]
        known[state] = sum(chance(plan, new, known) for new in more) / len(more) if more else float(not finished(plan, state))
    return known[state]


if __name__ == "__main__":
    plan = sys.argv[1:] or ["AB", "BA"]
    n, stuck, way = search(plan, False)
    risk = 100 * chance(plan, begin(plan), {})
    print(f"no rule: {n} states, {stuck} of them stuck")
    for k, text in enumerate(way):
        print(f"{k + 1:3}. {text}")
    print(f"a run with random events gets stuck in {risk:.1f} % of all cases")
    n1, stuck1, _ = search(plan, True)
    print(f"one slave at a time: {n1} states, {stuck1} of them stuck")
    if not sys.argv[1:]:
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "results", "facts", "deadlock.json")
        json.dump({"states": n, "stuck": stuck, "percent": round(risk, 1), "ruled": n1, "ruled_stuck": stuck1}, open(path, "w"))
