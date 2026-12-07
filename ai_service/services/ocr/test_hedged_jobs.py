# GUIDE: Automatic tests for hedged jobs. Run with: python -m unittest discover -s . -p "test_*.py" (in ai_service).
# TAGALOG: Awtomatikong test para sa hedged jobs. Tinitiyak na tama pa rin ang code.

"""A slow hosted job gets a second copy; the first copy to finish wins.

Real threads and real (short) waits; Baidu is scripted per job.
"""

import json
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

from services.ocr import official_api_client as api
from services.ocr.official_api_client import (
    DailyPageCounter,
    HostedOcrJobFailed,
    HostedOcrTimeout,
    HostedOcrUnavailable,
    HttpResponse,
    OfficialApiClient,
    TransportError,
)

FIXTURES = Path(__file__).resolve().parent / "fixtures"
JOB_URL = "https://ocr.example.invalid/api/v2/ocr/jobs"
TOKEN = "fake-token-for-tests-0123456789"
HEDGE = 0.2


def _json(status, payload):
    return HttpResponse(status, json.dumps(payload).encode())


def _state(state, **extra):
    return _json(200, {"code": 0, "msg": "Success", "data": {"state": state, **extra}})


class ScriptedBaidu:
    """Each submit starts the next scripted job.

    A job is "done" (finishes at once), "stuck" (never finishes),
    "outage" (the submit gets a 503), "rejected" (a 400 on submit) or
    "fails_later" (polls answer 503).
    """

    def __init__(self, *jobs):
        self.jobs = list(jobs)
        self.lock = threading.Lock()
        self.submits = []
        self.polls: dict[str, int] = {}
        self.downloads = []

    def __call__(self, method, url, headers, body, timeout):
        if method == "POST":
            with self.lock:
                number = len(self.submits) + 1
                self.submits.append(body)
                kind = self.jobs[number - 1] if number <= len(self.jobs) else "done"
            if kind == "outage":
                return _json(503, {"code": 500, "msg": "busy"})
            if kind == "rejected":
                return _json(400, {"code": 10001, "msg": "bad image"})
            return _json(200, {"code": 0, "data": {"jobId": f"job-{number}-{kind}"}})

        if url.startswith("https://files.example.invalid/"):
            with self.lock:
                self.downloads.append(url)
            return HttpResponse(200, (FIXTURES / "official_api_02_algebra.jsonl").read_bytes())

        job_id = url.rsplit("/", 1)[1]
        with self.lock:
            self.polls[job_id] = self.polls.get(job_id, 0) + 1
        if job_id.endswith("-done"):
            return _state(
                "done", resultUrl={"jsonUrl": f"https://files.example.invalid/{job_id}.jsonl"}
            )
        if job_id.endswith("-fails_later"):
            raise TransportError("TimeoutError")
        return _state("running")


def _client(baidu, *, deadline=30.0, max_jobs=3, hedge=HEDGE, cap=100, base_url=""):
    return OfficialApiClient(
        token=TOKEN,
        page_counter=DailyPageCounter(daily_cap=cap),
        job_url=JOB_URL,
        deadline_seconds=deadline,
        poll_seconds=0.5,
        transport=baidu,
        sleep=lambda seconds: time.sleep(0.01),
        hedge_after_seconds=hedge,
        max_jobs=max_jobs,
        source_base_url=base_url,
    )


def _parse(client):
    return client.parse_document(b"\xff\xd8\xff fake jpeg", "page.jpg")


class HedgedJobTests(unittest.TestCase):
    def setUp(self):
        # Copies are allowed with little of the short test deadline left.
        patcher = mock.patch.object(api, "HEDGE_MIN_SECONDS_LEFT", 0.5)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_a_fast_job_sends_one_copy_and_counts_one_page(self):
        baidu = ScriptedBaidu("done")
        client = _client(baidu)

        pages = _parse(client)

        self.assertTrue(pages)
        time.sleep(HEDGE * 2)
        self.assertEqual(len(baidu.submits), 1)
        self.assertEqual(client.page_counter.pages_today, 1)

    def test_a_stuck_job_gets_a_second_copy_and_the_copy_wins(self):
        baidu = ScriptedBaidu("stuck", "done")
        client = _client(baidu)

        with self.assertLogs("tactilelens.ai", "INFO") as logs:
            started = time.monotonic()
            pages = _parse(client)
            took = time.monotonic() - started

        self.assertTrue(pages)
        self.assertEqual(len(baidu.submits), 2)
        self.assertEqual(client.page_counter.pages_today, 2)
        self.assertGreaterEqual(took, HEDGE)
        self.assertLess(took, HEDGE * 4)
        self.assertEqual(baidu.downloads, ["https://files.example.invalid/job-2-done.jsonl"])
        self.assertTrue(any("sending copy 2 of 3" in line for line in logs.output))
        self.assertTrue(any("(copy 2," in line for line in logs.output))

    def test_the_losing_copy_stops_asking_after_the_winner(self):
        baidu = ScriptedBaidu("stuck", "done")
        _parse(_client(baidu))

        time.sleep(0.1)
        polls_then = baidu.polls["job-1-stuck"]
        time.sleep(0.3)

        self.assertEqual(baidu.polls["job-1-stuck"], polls_then)

    def test_at_most_three_copies_then_the_deadline(self):
        baidu = ScriptedBaidu("stuck", "stuck", "stuck", "done")
        client = _client(baidu, deadline=1.5)

        with self.assertRaises(HostedOcrTimeout):
            _parse(client)

        self.assertEqual(len(baidu.submits), 3)
        self.assertEqual(client.page_counter.pages_today, 3)

    def test_an_outage_gets_a_new_copy_at_once(self):
        baidu = ScriptedBaidu("outage", "done")
        client = _client(baidu, hedge=5.0)

        started = time.monotonic()
        pages = _parse(client)

        self.assertTrue(pages)
        self.assertEqual(len(baidu.submits), 2)
        self.assertLess(time.monotonic() - started, 2.0)

    def test_every_copy_failing_raises_the_first_error(self):
        baidu = ScriptedBaidu("outage", "outage", "outage", "done")

        with self.assertRaises(HostedOcrUnavailable):
            _parse(_client(baidu))

        self.assertEqual(len(baidu.submits), 3)

    def test_a_rejected_image_is_not_sent_again(self):
        baidu = ScriptedBaidu("rejected", "done")

        with self.assertRaises(HostedOcrJobFailed):
            _parse(_client(baidu))

        time.sleep(HEDGE * 2)
        self.assertEqual(len(baidu.submits), 1)

    def test_no_copy_when_too_little_of_the_deadline_is_left(self):
        baidu = ScriptedBaidu("stuck", "done")

        with mock.patch.object(api, "HEDGE_MIN_SECONDS_LEFT", 100.0):
            with self.assertRaises(HostedOcrTimeout):
                _parse(_client(baidu, deadline=1.0))

        self.assertEqual(len(baidu.submits), 1)

    def test_the_daily_cap_stops_new_copies_but_not_the_running_job(self):
        baidu = ScriptedBaidu("stuck", "done")
        client = _client(baidu, cap=1, deadline=1.0)

        with self.assertRaises(HostedOcrTimeout):
            _parse(client)

        self.assertEqual(len(baidu.submits), 1)

    def test_every_copy_sends_the_same_link(self):
        baidu = ScriptedBaidu("stuck", "done")
        client = _client(baidu, base_url="https://app.example.invalid/api/ocr-source")

        _parse(client)

        self.assertEqual(len(baidu.submits), 2)
        links = [json.loads(body)["fileUrl"] for body in baidu.submits]
        self.assertEqual(links[0], links[1])
        self.assertEqual(len(client.source_store), 0)

    def test_without_hedging_a_stuck_job_is_never_copied(self):
        baidu = ScriptedBaidu("stuck", "done")

        with self.assertRaises(HostedOcrTimeout):
            _parse(_client(baidu, hedge=0.0, deadline=1.0))

        self.assertEqual(len(baidu.submits), 1)


class HedgeSettingsTests(unittest.TestCase):
    def _from_env(self, **env):
        values = {"PADDLEOCR_ACCESS_TOKEN": "fake-token", **env}
        with mock.patch.dict("os.environ", values, clear=False):
            for name in ("PADDLEOCR_HEDGE_AFTER_SECONDS", "PADDLEOCR_MAX_JOBS"):
                if name not in env:
                    import os

                    os.environ.pop(name, None)
            return OfficialApiClient.from_environment()

    def test_render_defaults_are_15_s_and_3_copies(self):
        client = self._from_env()
        self.assertEqual(client.hedge_after_seconds, 15.0)
        self.assertEqual(client.max_jobs, 3)

    def test_settings_come_from_the_environment(self):
        client = self._from_env(PADDLEOCR_HEDGE_AFTER_SECONDS="20", PADDLEOCR_MAX_JOBS="2")
        self.assertEqual(client.hedge_after_seconds, 20.0)
        self.assertEqual(client.max_jobs, 2)

    def test_zero_turns_it_off_and_copies_never_exceed_3(self):
        self.assertEqual(self._from_env(PADDLEOCR_HEDGE_AFTER_SECONDS="0").hedge_after_seconds, 0.0)
        self.assertEqual(self._from_env(PADDLEOCR_MAX_JOBS="9").max_jobs, 3)


if __name__ == "__main__":
    unittest.main()
