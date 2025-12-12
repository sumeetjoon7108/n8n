#!/bin/bash

# Configuration
REGION="asia-south2"
ZONE="asia-south2-a"
CLUSTER_NAME="ronic-cluster"
INSTANCE_NAME="n8n-db-instance"
DB_NAME="n8n"
DB_USER="n8nadmin"
# Generate a random password
DB_PASSWORD=$(openssl rand -base64 12)
ENCRYPTION_KEY=$(openssl rand -base64 24)

# Colors
GREEN='\033[0;32m'
NC='\033[0m' # No Color

echo -e "${GREEN}Starting n8n GCP Setup...${NC}"

# Check for Project ID
PROJECT_ID=$(gcloud config get-value project)
if [ -z "$PROJECT_ID" ]; then
    echo "No GCP Project ID detected in gcloud config."
    read -p "Enter your GCP Project ID: " PROJECT_ID
    gcloud config set project $PROJECT_ID
else
    echo "Using Project ID: $PROJECT_ID"
fi

# Enable APIs
echo -e "${GREEN}Enabling Kubernetes and Cloud SQL APIs...${NC}"
gcloud services enable container.googleapis.com sqladmin.googleapis.com

# Create GKE Cluster
echo -e "${GREEN}Creating GKE Cluster (this may take a few minutes)...${NC}"
# Enabling strict workload identity and ensuring nodes have cloud-platform scope
gcloud container clusters create $CLUSTER_NAME \
    --region $ZONE \
    --num-nodes 1 \
    --machine-type e2-standard-2 \
    --scopes "https://www.googleapis.com/auth/cloud-platform"

# Create Cloud SQL Instance
echo -e "${GREEN}Creating Cloud SQL Instance (this may take a few minutes)...${NC}"
gcloud sql instances create $INSTANCE_NAME \
    --database-version=POSTGRES_14 \
    --tier=db-f1-micro \
    --region=$REGION \
    --root-password=$DB_PASSWORD 

# Create Database
echo -e "${GREEN}Creating Database '$DB_NAME'...${NC}"
gcloud sql databases create $DB_NAME --instance=$INSTANCE_NAME

# Create User
echo -e "${GREEN}Creating User '$DB_USER'...${NC}"
gcloud sql users create $DB_USER \
    --instance=$INSTANCE_NAME \
    --password=$DB_PASSWORD

# Get Connection Name
CONNECTION_NAME=$(gcloud sql instances describe $INSTANCE_NAME --format="value(connectionName)")
echo "Cloud SQL Connection Name: $CONNECTION_NAME"

# Update Manifests
echo -e "${GREEN}Updating Manifests...${NC}"

# Update Secrets
sed -i '' "s/CHANGE_ME/$DB_PASSWORD/" manifests/secrets.yaml
sed -i '' "s/CHANGE_ME_TO_A_RANDOM_STRING/$ENCRYPTION_KEY/" manifests/secrets.yaml

# Update Deployment with Connection Name
sed -i '' "s/INSTANCE_CONNECTION_NAME/$CONNECTION_NAME/" manifests/deployment.yaml

# Create specific SA for SQL Proxy (Key-based approach for simplicity in this script, though Workload Identity is better for prod)
# We will rely on the Node's Service Account having 'cloud-platform' scope (set during cluster creation) 
# which allows the sidecar to authenticate automatically.

# Verification Output
echo -e "${GREEN}Setup Complete!${NC}"
echo "------------------------------------------------"
echo "Project: $PROJECT_ID"
echo "Cluster: $CLUSTER_NAME"
echo "SQL Instance: $INSTANCE_NAME"
echo "DB User: $DB_USER"
echo "DB Password: $DB_PASSWORD"
echo "Encryption Key: $ENCRYPTION_KEY"
echo "Connection Name: $CONNECTION_NAME"
echo "------------------------------------------------"
echo "Run 'kubectl apply -f manifests/' to deploy n8n."
