"""losses.py - counts missing packets, also when some of them come late or twice (Exercise 25.6)"""


# [class
class Losses:
    def __init__(self):
        self.next = None                   # one more than the newest
        self.missing = set()
        self.in_board = 0

    def packet(self, number, lost):
        if self.next is None:
            self.next, self.lost = number, lost
        step = (number - self.next) % 2 ** 32
        if step >= 2 ** 31:                # old: late, or the second time
            self.missing.discard(number)
            return
        self.missing |= {(self.next + k) % 2 ** 32 for k in range(step)}
        self.in_board += (lost - self.lost) % 2 ** 16
        self.next, self.lost = (number + 1) % 2 ** 32, lost

    @property
    def on_the_way(self):
        return len(self.missing) - self.in_board
# ]class
