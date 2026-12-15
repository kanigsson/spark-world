"""Shared checks and measurements, including the independent oracle's bounds."""

CASES = [
    ("early_clear", "sync", 2),
    ("skip_checkpoint", "sync", 2),
    ("early_publish", "sync", 3),
    ("early_snapshot", "sync", 1),
    ("no_log_flush", "reorder", 1),
    ("no_home_flush", "reorder", 2),
    ("no_bank_flush", "reorder", 2),
    ("no_commit_flush", "fifo", 1),
]
