"""Accept only a strict owner-created release request or manual dispatch."""
import json
import os
import re
from pathlib import Path

OWNER = "cleitonguedes88-wq"
REPO = OWNER + "/kindle-smart-display"


def unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate request field")
        result[key] = value
    return result


def parse_request(event_name, event, env):
    if env.get("GITHUB_REF") != "refs/heads/main" or env.get("GITHUB_REPOSITORY") != REPO:
        raise ValueError("trusted main only")
    if event_name == "issues":
        issue = event["issue"]
        if (event.get("action") != "opened" or issue.get("title") != "KSD Remote Release Request"
                or issue.get("author_association") != "OWNER"
                or issue.get("user", {}).get("login") != OWNER
                or event.get("sender", {}).get("login") != OWNER):
            raise ValueError("owner-created release requests only")
        body = issue.get("body")
        if not isinstance(body, str) or len(body) > 1024:
            raise ValueError("invalid request body")
        request = json.loads(body, object_pairs_hook=unique)
        if not isinstance(request, dict) or set(request) != {"candidate_commit", "payload_sha256", "version"}:
            raise ValueError("invalid request fields")
        values = tuple(request[k] for k in ("candidate_commit", "payload_sha256", "version"))
    elif event_name == "workflow_dispatch":
        values = tuple(env.get(k) for k in ("CANDIDATE_SHA", "PAYLOAD_SHA256", "RELEASE_VERSION"))
    else:
        raise ValueError("unsupported event")
    patterns = (r"[0-9a-f]{40}", r"[0-9a-f]{64}",
                r"(0|[1-9][0-9]{0,6})\.(0|[1-9][0-9]{0,6})\.(0|[1-9][0-9]{0,6})")
    if not all(isinstance(v, str) and re.fullmatch(p, v) for v, p in zip(values, patterns)):
        raise ValueError("invalid request values")
    return values


def main():
    event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
    candidate, payload, version = parse_request(os.environ["GITHUB_EVENT_NAME"], event, os.environ)
    with open(os.environ["GITHUB_ENV"], "a", encoding="utf-8") as f:
        f.write(f"CANDIDATE_SHA={candidate}\nPAYLOAD_SHA256={payload}\nRELEASE_VERSION={version}\n")
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as f:
        f.write(f"candidate={candidate}\npayload={payload}\nversion={version}\n")
    print("OK: strict release request validated")


if __name__ == "__main__":
    main()
