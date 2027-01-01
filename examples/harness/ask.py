"""Ask the harness a question. Usage: ask.py <harness ARN> <session ID> <question>"""

import sys

import boto3

harness_arn, session_id, question = sys.argv[1:]

# The Region is the fourth part of the ARN.
client = boto3.client("bedrock-agentcore", region_name=harness_arn.split(":")[3])

response = client.invoke_harness(
    harnessArn=harness_arn,
    runtimeSessionId=session_id,
    actorId="user-1",
    messages=[{"role": "user", "content": [{"text": question}]}],
)

for event in response["stream"]:
    if "contentBlockStart" in event:
        tool = event["contentBlockStart"].get("start", {}).get("toolUse")
        if tool:
            print(f"[tool: {tool['name']}]")
    elif "contentBlockDelta" in event:
        print(event["contentBlockDelta"]["delta"].get("text", ""), end="", flush=True)
    elif "messageStop" in event:
        print()
        reason = event["messageStop"]["stopReason"]
        if reason not in ("end_turn", "tool_use", "tool_result"):
            sys.exit(f"The agent stopped early: {reason}")
    else:
        for name in ("internalServerException", "runtimeClientError", "validationException"):
            if name in event:
                sys.exit(f"{name}: {event[name].get('message', 'no message')}")
