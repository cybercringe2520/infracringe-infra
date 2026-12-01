"""Cost kill switch, started by the budget alert through SNS.

Scales EKS managed node groups to zero, stops RDS instances, deletes NAT
gateways and releases the Elastic IPs they leave behind. Only resources tagged
Project=<PROJECT_TAG> are touched. With DRY_RUN=true it only logs what it would do.
"""

import json
import logging
import os

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

PROJECT = os.environ["PROJECT_TAG"]
DRY_RUN = os.environ.get("DRY_RUN", "true").lower() == "true"

eks = boto3.client("eks")
ec2 = boto3.client("ec2")
rds = boto3.client("rds")

PROJECT_FILTER = {"Name": "tag:Project", "Values": [PROJECT]}


def scale_eks_nodegroups():
    actions = []
    for page in eks.get_paginator("list_clusters").paginate():
        for cluster in page["clusters"]:
            ng_pages = eks.get_paginator("list_nodegroups").paginate(clusterName=cluster)
            for ng_page in ng_pages:
                for name in ng_page["nodegroups"]:
                    ng = eks.describe_nodegroup(clusterName=cluster, nodegroupName=name)["nodegroup"]
                    if ng.get("tags", {}).get("Project") != PROJECT:
                        continue
                    scaling = ng["scalingConfig"]
                    if scaling["desiredSize"] == 0:
                        continue
                    actions.append(f"eks:{cluster}/{name}")
                    if not DRY_RUN:
                        eks.update_nodegroup_config(
                            clusterName=cluster,
                            nodegroupName=name,
                            scalingConfig={
                                "minSize": 0,
                                "desiredSize": 0,
                                "maxSize": scaling["maxSize"],
                            },
                        )
    return actions


def stop_rds_instances():
    actions = []
    for page in rds.get_paginator("describe_db_instances").paginate():
        for db in page["DBInstances"]:
            tags = {t["Key"]: t["Value"] for t in db.get("TagList", [])}
            if tags.get("Project") != PROJECT:
                continue
            if db["DBInstanceStatus"] != "available":
                continue
            db_id = db["DBInstanceIdentifier"]
            actions.append(f"rds:{db_id}")
            if not DRY_RUN:
                rds.stop_db_instance(DBInstanceIdentifier=db_id)
    return actions


def nat_gateway_ids(states):
    ids = []
    pages = ec2.get_paginator("describe_nat_gateways").paginate(
        Filters=[PROJECT_FILTER, {"Name": "state", "Values": states}]
    )
    for page in pages:
        ids.extend(nat["NatGatewayId"] for nat in page["NatGateways"])
    return ids


def delete_nat_gateways():
    actions = []
    for nat_id in nat_gateway_ids(["pending", "available"]):
        actions.append(f"nat:{nat_id}")
        if not DRY_RUN:
            ec2.delete_nat_gateway(NatGatewayId=nat_id)
    return actions


def release_unattached_eips():
    if not DRY_RUN:
        deleting = nat_gateway_ids(["deleting"])
        if deleting:
            logger.info("Waiting for NAT gateways to finish deleting: %s", deleting)
            ec2.get_waiter("nat_gateway_deleted").wait(
                NatGatewayIds=deleting,
                WaiterConfig={"Delay": 10, "MaxAttempts": 24},
            )

    actions = []
    for addr in ec2.describe_addresses(Filters=[PROJECT_FILTER])["Addresses"]:
        if "AssociationId" in addr:
            continue
        alloc_id = addr["AllocationId"]
        actions.append(f"eip:{alloc_id}")
        if not DRY_RUN:
            ec2.release_address(AllocationId=alloc_id)
    return actions


def handler(event, context):
    for record in event.get("Records", []):
        logger.info("Triggered by SNS message: %s", record.get("Sns", {}).get("Subject"))

    results = {}
    failed = []
    for name, step in (
        ("eks", scale_eks_nodegroups),
        ("rds", stop_rds_instances),
        ("nat", delete_nat_gateways),
        ("eip", release_unattached_eips),
    ):
        try:
            results[name] = step()
        except Exception:
            logger.exception("Step %s failed", name)
            results[name] = "error"
            failed.append(name)

    summary = {"dry_run": DRY_RUN, "actions": results}
    logger.info(json.dumps(summary))

    if failed:
        raise RuntimeError(f"Kill switch steps failed: {failed}")
    return summary
