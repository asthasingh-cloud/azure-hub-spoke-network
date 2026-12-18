#!/bin/bash
set -e

# Variables
RG="RG-NETWORKING-PROJECT"
LOCATION="centralindia"
DNS_ZONE="internal.cloud.local"

echo "1. Creating Resource Group..."
az group create \
  --name $RG \
  --location $LOCATION

echo "2. Creating VNets and Subnets..."
# Hub-VNet
az network vnet create \
  --resource-group $RG \
  --name Hub-VNet \
  --address-prefixes 10.0.0.0/16 \
  --subnet-name Management-Subnet \
  --subnet-prefixes 10.0.0.0/24

# Spoke-Web-VNet
az network vnet create \
  --resource-group $RG \
  --name Spoke-Web-VNet \
  --address-prefixes 10.1.0.0/16 \
  --subnet-name web-subnet \
  --subnet-prefixes 10.1.1.0/24

# Spoke-App-VNet
az network vnet create \
  --resource-group $RG \
  --name Spoke-App-VNet \
  --address-prefixes 10.2.0.0/16 \
  --subnet-name app-subnet \
  --subnet-prefixes 10.2.1.0/24

echo "3. Configuring Bidirectional VNet Peerings..."
# Hub <-> Spoke-Web
az network vnet peering create \
  --resource-group $RG \
  --name Hub-to-SpokeWeb \
  --vnet-name Hub-VNet \
  --remote-vnet Spoke-Web-VNet \
  --allow-vnet-access \
  --allow-forwarded-traffic

az network vnet peering create \
  --resource-group $RG \
  --name SpokeWeb-to-Hub \
  --vnet-name Spoke-Web-VNet \
  --remote-vnet Hub-VNet \
  --allow-vnet-access \
  --allow-forwarded-traffic

# Hub <-> Spoke-App
az network vnet peering create \
  --resource-group $RG \
  --name Hub-to-SpokeApp \
  --vnet-name Hub-VNet \
  --remote-vnet Spoke-App-VNet \
  --allow-vnet-access \
  --allow-forwarded-traffic

az network vnet peering create \
  --resource-group $RG \
  --name SpokeApp-to-Hub \
  --vnet-name Spoke-App-VNet \
  --remote-vnet Hub-VNet \
  --allow-vnet-access \
  --allow-forwarded-traffic

echo "4. Creating NSG and Associating with app-subnet..."
az network nsg create \
  --resource-group $RG \
  --name NSG-App-Tier

az network nsg rule create \
  --resource-group $RG \
  --nsg-name NSG-App-Tier \
  --name Allow-Web-Subnet-Inbound \
  --priority 100 \
  --direction Inbound \
  --access Allow \
  --protocol Tcp \
  --source-address-prefixes 10.1.1.0/24 \
  --source-port-ranges '*' \
  --destination-address-prefixes 10.2.1.0/24 \
  --destination-port-ranges 80 443

az network vnet subnet update \
  --resource-group $RG \
  --vnet-name Spoke-App-VNet \
  --name app-subnet \
  --network-security-group NSG-App-Tier

echo "5. Creating Private DNS Zone and VNet Links..."
az network private-dns zone create \
  --resource-group $RG \
  --name $DNS_ZONE

az network private-dns link vnet create \
  --resource-group $RG \
  --zone-name $DNS_ZONE \
  --name link-spoke-web \
  --virtual-network Spoke-Web-VNet \
  --registration-enabled true

az network private-dns link vnet create \
  --resource-group $RG \
  --zone-name $DNS_ZONE \
  --name link-spoke-app \
  --virtual-network Spoke-App-VNet \
  --registration-enabled true

echo "6. Creating Custom Route Table (UDR) and Associating with web-subnet..."
az network route-table create \
  --resource-group $RG \
  --name Spoke-Transit-Route \
  --location $LOCATION

az network route-table route create \
  --resource-group $RG \
  --route-table-name Spoke-Transit-Route \
  --name Force-Through-Hub-Router \
  --address-prefix 10.2.0.0/16 \
  --next-hop-type VirtualAppliance \
  --next-hop-ip-address 10.0.0.4

az network vnet subnet update \
  --resource-group $RG \
  --vnet-name Spoke-Web-VNet \
  --name web-subnet \
  --route-table Spoke-Transit-Route

echo "Deployment complete!"
