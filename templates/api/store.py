"""In-memory data layer. Keep it boring; swap for a DB later if the demo needs it."""
from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime, timezone


@dataclass
class Item:
    id: int
    title: str
    created_at: str


@dataclass
class Store:
    items: list[Item] = field(default_factory=list)
    _next_id: int = 1

    def list(self) -> list[dict]:
        return [item.__dict__ for item in self.items]

    def add(self, title: str) -> dict:
        item = Item(
            id=self._next_id,
            title=title.strip(),
            created_at=datetime.now(timezone.utc).isoformat(),
        )
        self._next_id += 1
        self.items.append(item)
        return item.__dict__

    def reset(self) -> None:
        self.items.clear()
        self._next_id = 1


store = Store()
