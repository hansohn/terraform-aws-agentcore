"""AgentCore Gateway tools that get and refund sample orders.

The gateway sends the arguments of the tool as the event, and its name in the context.
"""

ORDERS = {"1001": "shipped", "1002": "processing"}


def handler(event, context):
    # The name has the form <target>___<tool>.
    tool = context.client_context.custom["bedrockAgentCoreToolName"].split("___")[-1]
    order_id = event["order_id"]
    if order_id not in ORDERS:
        return {"order_id": order_id, "status": "not found"}
    if tool == "refund_order":
        return {"order_id": order_id, "refunded_cents": event["amount_cents"]}
    return {"order_id": order_id, "status": ORDERS[order_id]}
