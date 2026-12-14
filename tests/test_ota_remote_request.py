import copy
import json
import unittest

from remote_release_request import OWNER, REPO, parse_request


class ReleaseRequestTest(unittest.TestCase):
    def setUp(self):
        self.values = ("a"*40, "b"*64, "1.4.4")
        self.env = dict(GITHUB_REF="refs/heads/main", GITHUB_REPOSITORY=REPO,
                        CANDIDATE_SHA=self.values[0], PAYLOAD_SHA256=self.values[1],
                        RELEASE_VERSION=self.values[2])
        self.event = {"action": "opened", "sender": {"login": OWNER}, "issue": {
            "title": "KSD Remote Release Request", "author_association": "OWNER",
            "user": {"login": OWNER}, "body": json.dumps(dict(zip(
                ("candidate_commit", "payload_sha256", "version"), self.values)))}}

    def test_manual_and_owner_request(self):
        self.assertEqual(parse_request("workflow_dispatch", {}, self.env), self.values)
        self.assertEqual(parse_request("issues", self.event, self.env), self.values)

    def test_untrusted_events(self):
        for path, val in [(("sender", "login"), "other"), (("issue", "author_association"), "NONE"),
                          (("issue", "title"), "other"), (("issue", "user", "login"), "other"),
                          (("action",), "edited")]:
            event = copy.deepcopy(self.event)
            target = event
            for field in path[:-1]:
                target = target[field]
            target[path[-1]] = val
            with self.subTest(path=path), self.assertRaises(ValueError):
                parse_request("issues", event, self.env)
        with self.assertRaises(ValueError):
            parse_request("issues", self.event, dict(self.env, GITHUB_REF="refs/heads/other"))

    def test_invalid_input(self):
        for body in ['{}', '[]', '{"version":"1","version":"2"}',
                     json.dumps({"candidate_commit": "a"*40, "payload_sha256": "b"*64,
                                 "version": "1.4.4\nINJECTED=1"}),
                     json.dumps({"candidate_commit": "a"*40, "payload_sha256": "b"*64,
                                 "version": "1.4.4", "extra": True})]:
            event = copy.deepcopy(self.event)
            event["issue"]["body"] = body
            with self.subTest(body=body), self.assertRaises(ValueError):
                parse_request("issues", event, self.env)


if __name__ == "__main__":
    unittest.main()
