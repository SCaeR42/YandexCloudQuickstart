#!/bin/bash

# Названия сетей
NETWORK_NAME_EXTERNAL="external-bastion-network"
NETWORK_NAME_INTERNAL="internal-bastion-network"

# Подсети
SUBNET_EXTERNAL="external-subnet-b"
SUBNET_INTERNAL="internal-subnet-b"


yc compute instance delete --name bastion-host
yc compute instance delete --name internal-host-1
yc compute instance delete --name internal-host-2


for net in $SUBNET_EXTERNAL $SUBNET_INTERNAL; do
    yc vpc subnet delete --name $net
done

for net in $NETWORK_NAME_EXTERNAL $NETWORK_NAME_INTERNAL; do
    yc vpc net delete --name $net
done

