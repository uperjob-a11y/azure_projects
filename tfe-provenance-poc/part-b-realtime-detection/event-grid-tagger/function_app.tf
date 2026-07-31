###############################################################################
# event-grid-tagger/function_app.tf — Azure Function configuration
#
# This Terraform config deploys the Function that tags resources based on
# Activity Log events. The actual tagging logic lives in src/
###############################################################################

# Note: The actual Function App deployment is handled in ../main.tf
# This file documents the structure and configuration of the Event Grid-triggered function.
#
# Deploy the function code via:
# func azure functionapp publish <function-app-name> --build remote
#
# Or use the Terraform null_resource with local-exec to deploy automatically.
