"""M6.1 identity spike: echo the Function URL request context (Epic 1b design D1-D3).

Logs and returns requestContext.authorizer, so the spike can see whether a
Cognito identity reaches a Lambda behind an AWS_IAM Function URL.
Throwaway: deleted with the spike stack.
"""
import json


def handler(event, context):
    authorizer = event.get("requestContext", {}).get("authorizer")
    print(json.dumps({"spike": "authorizer", "authorizer": authorizer}))
    return {
        "statusCode": 200,
        "headers": {"content-type": "application/json"},
        "body": json.dumps({"authorizer": authorizer}),
    }
