"""
Azure Function: Provenance Tagger

Triggered by Event Grid subscription to Activity Log resource write events.
For each new resource:
  1. Extracts who created it from the Activity Log event (caller identity).
  2. Determines if it was created by TFE or manually.
  3. Tags the resource with provenance metadata.
  4. Sends alert via webhook (Slack, Teams, etc.).

Deployment:
  func azure functionapp publish <app-name> --build remote
"""

import azure.functions as func
import json
import os
from datetime import datetime
from azure.identity import DefaultAzureCredential
from azure.mgmt.resource import ResourceManagementClient
from azure.mgmt.resource.resources.models import GenericResource
import requests
import logging

# Environment variables
TFE_PRINCIPAL_NAME = os.environ.get("TFE_PRINCIPAL_NAME", "terraform-enterprise")
ALERT_ONLY_ON_MANUAL = os.environ.get("ALERT_ONLY_ON_MANUAL", "true").lower() == "true"
ALERT_WEBHOOK_URL = os.environ.get("ALERT_WEBHOOK_URL", "")

logger = logging.getLogger("provenance_tagger")


def get_caller_identity(event_data):
    """Extract caller identity from Activity Log event."""
    claims = event_data.get("claims", {})
    caller = claims.get("oid") or claims.get("sub") or event_data.get("caller", "unknown")
    caller_name = claims.get("name", "unknown")
    return caller, caller_name


def is_from_tfe(caller_name):
    """Check if the caller is the TFE service principal."""
    return TFE_PRINCIPAL_NAME.lower() in caller_name.lower()


def get_provenance_tags(event_data, source):
    """Build provenance tags for the resource."""
    caller, caller_name = get_caller_identity(event_data)
    event_time = event_data.get("eventTime", datetime.utcnow().isoformat())

    return {
        "provenance:managed_by": "terraform-enterprise" if source == "tfe" else "manual",
        "provenance:created_by": caller_name,
        "provenance:created_at": event_time,
        "provenance:detected_by": "event-grid-tagger",
    }


def tag_resource(subscription_id, resource_id, tags):
    """Tag a resource using Azure Resource Management API."""
    try:
        credential = DefaultAzureCredential()
        client = ResourceManagementClient(credential, subscription_id)

        # Extract resource group and resource name from resource_id
        # Format: /subscriptions/{sub}/resourceGroups/{rg}/providers/{provider}/{type}/{name}
        parts = resource_id.split("/")
        rg_index = parts.index("resourceGroups") + 1
        resource_group = parts[rg_index]

        # Get existing resource
        api_version = "2021-04-01"  # Generic API version for most resources

        # Merge tags with existing tags
        existing = client.resources.get_by_id(resource_id, api_version)
        existing_tags = existing.tags or {}
        existing_tags.update(tags)

        # Update resource with new tags
        client.resources.create_or_update_by_id(
            resource_id,
            api_version,
            {"location": existing.location, "tags": existing_tags}
        )
        logger.info(f"Tagged resource {resource_id}")
        return True
    except Exception as e:
        logger.error(f"Failed to tag resource {resource_id}: {str(e)}")
        return False


def send_alert(event_data, tags, resource_id):
    """Send alert via webhook (e.g., Slack incoming webhook)."""
    if not ALERT_WEBHOOK_URL:
        return

    try:
        caller, caller_name = get_caller_identity(event_data)
        managed_by = tags.get("provenance:managed_by", "unknown")

        # Slack message format
        payload = {
            "text": f"🔔 Provenance Alert",
            "blocks": [
                {
                    "type": "section",
                    "text": {
                        "type": "mrkdwn",
                        "text": f"*Resource Creation Detected*\n"
                               f"Resource: `{resource_id}`\n"
                               f"Created by: `{caller_name}`\n"
                               f"Type: `{managed_by.upper()}`\n"
                               f"Time: `{event_data.get('eventTime', 'unknown')}`"
                    }
                }
            ]
        }

        if managed_by == "manual" or not ALERT_ONLY_ON_MANUAL:
            requests.post(ALERT_WEBHOOK_URL, json=payload)
            logger.info(f"Alert sent for {resource_id}")
    except Exception as e:
        logger.error(f"Failed to send alert: {str(e)}")


def main(req: func.HttpRequest, context: func.Context) -> func.HttpResponse:
    """Main entry point for Event Grid triggered function."""

    logger.info(f"Provenance tagger function triggered")

    try:
        body = req.get_json()
    except ValueError:
        return func.HttpResponse(
            json.dumps({"error": "Invalid JSON"}),
            status_code=400,
            mimetype="application/json"
        )

    # Handle Event Grid validation handshake
    if isinstance(body, list) and len(body) > 0:
        if body[0].get("eventType") == "Microsoft.EventGrid.SubscriptionValidationEvent":
            return func.HttpResponse(
                json.dumps({"validationResponse": body[0].get("data", {}).get("validationCode")}),
                status_code=200,
                mimetype="application/json"
            )

    # Process Activity Log events
    events = body if isinstance(body, list) else [body]
    processed = 0

    for event in events:
        # Skip non-activity log events
        if event.get("eventType") != "Microsoft.EventGrid.EventGridEvent":
            continue

        event_data = event.get("data", {})
        resource_id = event_data.get("resourceId", "")
        caller, caller_name = get_caller_identity(event_data)

        if not resource_id:
            logger.warning("Event missing resourceId, skipping")
            continue

        # Determine if this is a TFE run
        source = "tfe" if is_from_tfe(caller_name) else "manual"

        # Skip non-manual if ALERT_ONLY_ON_MANUAL is set
        if ALERT_ONLY_ON_MANUAL and source != "manual":
            logger.info(f"Skipping TFE resource {resource_id}")
            continue

        # Get tags to apply
        tags = get_provenance_tags(event_data, source)

        # Extract subscription from resource_id
        parts = resource_id.split("/")
        sub_index = parts.index("subscriptions") + 1
        subscription_id = parts[sub_index]

        # Tag the resource
        if tag_resource(subscription_id, resource_id, tags):
            processed += 1

        # Send alert
        send_alert(event_data, tags, resource_id)

    logger.info(f"Processed {processed} events")

    return func.HttpResponse(
        json.dumps({"processed": processed}),
        status_code=200,
        mimetype="application/json"
    )
