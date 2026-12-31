"""AgentCore Gateway tool that returns the status of an order.

The gateway sends the arguments of the tool as the event.
"""

ORDERS = {"1001": "shipped", "1002": "processing"}


def handler(event, context):
    order_id = event["order_id"]
    return {"order_id": order_id, "status": ORDERS.get(order_id, "not found")}
