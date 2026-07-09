#!/bin/bash
# OCI Cloud Shell Deployment Script for Toronto Connect Function

# Set variables
COMPARTMENT_OCID="ocid1.compartment.oc1..aaaaaaaaffc6kqwfxeodv7vywuxdmblmkr7ywvwmowafffukjbzswtolaapq"
TENANCY_NAMESPACE="yzxhdgd0d9gz"
REGION="ca-toronto-1"
APP_NAME="toronto_connect_app"
REGISTRY_NAME="toronto_connect_registry"

echo "======================================================"
echo "Starting OCI Function Deployment in Cloud Shell"
echo "======================================================"

# 1. Create and configure Fn context
echo "Configuring Fn context..."
fn create context toronto_connect_context --provider oracle
fn use context toronto_connect_context

# 2. Update context details
fn update context oracle.compartment-id "$COMPARTMENT_OCID"
fn update context registry "$REGION.ocir.io/$TENANCY_NAMESPACE/$REGISTRY_NAME"
fn update context api-url "https://functions.$REGION.oraclecloud.com"

# 3. Create OCI Registry repository (optional helper, fn deploy will attempt to create it)
echo "Deploying OCI Function to App: $APP_NAME..."
# Run fn deploy with verbose output
fn -v deploy --app "$APP_NAME"

echo "======================================================"
echo "Deployment finished. Please verify in the OCI Console."
echo "======================================================"
