#!/usr/bin/env python3
"""Module docstring
spanning lines."""
import os


@dataclass
class Point:
    x: int = 0

    def norm(self, k=2.5):
        # a comment
        s = f"x={self.x}" + r'raw'
        return None if k else 0x1F


def main():
    print('''one
two''')
