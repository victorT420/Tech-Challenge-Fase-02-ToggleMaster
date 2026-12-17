"""Execute dentro de analytics-service usando o comando no README."""
import json
import os
import time
import uuid
from urllib.request import Request, urlopen

import boto3

name = "smoke-" + uuid.uuid4().hex
flag = "http://flag-service:8002/flags"
rule = "http://targeting-service:8003/rules"
evaluate = f"http://evaluation-service:8004/evaluate?flag_name={name}&user_id=test"


def request(url, payload=None, method=None):
    headers = {"Authorization": "Bearer tm_key_local", "Content-Type": "application/json"}
    body = json.dumps(payload).encode() if payload else None
    with urlopen(Request(url, data=body, headers=headers, method=method), timeout=10) as r:
        if r.status != 204:
            return json.load(r)


db = boto3.resource("dynamodb", region_name=os.environ["AWS_REGION"],
                    endpoint_url=os.environ["AWS_ENDPOINT_URL_DYNAMODB"])
table = db.Table(os.environ["AWS_DYNAMODB_TABLE"])
request(flag, {"name": name, "is_enabled": True})
try:
    request(rule, {"flag_name": name, "rules": {"type": "PERCENTAGE", "value": 0}})
    try:
        for _ in range(2):
            decision = request(evaluate)
            if decision != {"flag_name": name, "user_id": "test", "result": False}:
                raise RuntimeError(decision)
        for _ in range(30):
            result = table.scan(ConsistentRead=True, FilterExpression="flag_name = :n",
                                ExpressionAttributeValues={":n": name})
            if any(item["result"] is False and item["user_id"] == "test"
                   for item in result["Items"]):
                print("OK: auth, flags, targeting, evaluation, SQS e DynamoDB", name)
                break
            time.sleep(1)
        else:
            raise RuntimeError("Evento ausente no DynamoDB")
    finally:
        request(rule + "/" + name, method="DELETE")
finally:
    request(flag + "/" + name, method="DELETE")
