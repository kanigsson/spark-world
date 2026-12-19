"""Small, fixed local capacity check, entirely against throwaway accounts."""
import concurrent.futures
import contextlib
import statistics
import time
from pathlib import Path
from urllib.parse import urlencode

from service import Sites, PASSWORDS


def test():
    with contextlib.ExitStack() as stack:
        sites = Sites(stack)
        user = "notes"
        proc = sites.services[user]
        started = time.monotonic()
        session = sites.login(user)
        print(f"Login including form and two TLS connections: {(time.monotonic()-started)*1000:.1f} ms")
        submissions = []
        for _ in range(12):
            path, headers, token = sites.form(user)
            body = urlencode(dict(csrf=token, user="alice", password="deliberately wrong"))
            submissions.append((user, "POST", path, body, headers))

        def verify():
            start = time.monotonic()
            assert sites.private(user, session) == 200
            return 1000 * (time.monotonic() - start)

        idle = [verify() for _ in range(20)]
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
            checks = [pool.submit(sites.request, *args) for args in submissions]
            busy = [verify() for _ in range(30)]
            replies = [f.result()[0] for f in checks]
        assert set(replies) == {401, 429}, replies
        rss = next(line for line in Path(f"/proc/{proc.pid}/status").read_text().splitlines()
                   if line.startswith("VmHWM:"))
        print(f"Rejected {replies.count(401)} and throttled {replies.count(429)} logins. {rss}")
        for name, samples in [("idle", idle), ("during burst", busy)]:
            print(f"{name} TLS + verify + app median {statistics.median(samples):.1f} ms,"
                  f" max {max(samples):.1f} ms")
        assert len(sites.apps[user].calls) == 50


if __name__ == "__main__":
    test()
