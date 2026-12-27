"""Send a Slack message when a task fails."""

import json
import logging
import os
from urllib.request import Request, urlopen

log = logging.getLogger(__name__)


def notify_failure(context) -> None:
    ti = context["ti"]
    text = (
        f":red_circle: CDEBite pipeline failed\n*Task:* {ti.task_id}\n*Run:* {ti.run_id}\n"
        f"*Attempt:* {ti.try_number}\n*Error:* {str(context.get('exception'))[:500]}"
    )
    log.error(text)
    webhook = os.environ.get("SLACK_WEBHOOK_URL", "").strip()
    if not webhook:
        return
    try:
        body = json.dumps({"text": text}).encode()
        urlopen(Request(webhook, body, {"Content-Type": "application/json"}), timeout=10).close()
    except Exception:
        log.exception("Could not send the Slack alert")
