#!/bin/bash

# https://yandex.cloud/ru/docs/cli/quickstart

# Идентификаторы
CLOUD_ID="******"
FOLDER_ID="******"
ZONE="ru-central1-b"
IMAGE_FAMILY="ubuntu-2204-lts"

# Названия сетей
NETWORK_NAME_EXTERNAL="external-bastion-network"
NETWORK_NAME_INTERNAL="internal-bastion-network"

# Подсети
SUBNET_EXTERNAL="external-subnet-b"
SUBNET_INTERNAL="internal-subnet-b"

# Параметры бастиона и доступа

BASTION_IP_ID="******"
BASTION_IP="******"
# BASTION_IP=$(yc vpc address get $BASTION_IP_ID --format json | jq -r '.externalIpAddress.address')

SSH_KEY_PATH="/c/Users/USER_NAME/.ssh/id_rsa.pub"
SSH_KEY_PRIVATE="/c/Users/USER_NAME/.ssh/id_rsa"
USER_NAME=ycuser

echo "🚀 Создание сегментированной инфраструктуры (External & Internal)..."

# 1. Создание сетей
for net in $NETWORK_NAME_EXTERNAL $NETWORK_NAME_INTERNAL; do
    if ! yc vpc network get $net --folder-id $FOLDER_ID &>/dev/null; then
        yc vpc network create --name $net --cloud-id $CLOUD_ID --folder-id $FOLDER_ID --description "Network for $net"
    fi
done

# 2. Создание подсетей
# Внешняя (для бастиона)
if ! yc vpc subnet get $SUBNET_EXTERNAL --folder-id $FOLDER_ID &>/dev/null; then
    yc vpc subnet create --name $SUBNET_EXTERNAL --network-name $NETWORK_NAME_EXTERNAL \
    --range "192.168.10.0/24" --zone $ZONE --folder-id $FOLDER_ID
fi

# Внутренняя (для приватных хостов)
if ! yc vpc subnet get $SUBNET_INTERNAL --folder-id $FOLDER_ID &>/dev/null; then
    yc vpc subnet create --name $SUBNET_INTERNAL --network-name $NETWORK_NAME_INTERNAL \
      --range "10.10.0.0/24" --zone $ZONE --folder-id $FOLDER_ID
fi

# 3. Создание Bastion Host с ДВУМЯ интерфейсами
# Первый интерфейс (index 0) будет во внешней сети с вашим статическим IP
# Второй интерфейс (index 1) будет во внутренней сети
echo "🛡️ Создание bastion-host с двойным сетевым интерфейсом..."

SSH_KEY_CONTENT=$(cat $SSH_KEY_PATH)

# Создание cloud‑config с экранированием
cat > cloud-config-temp.yaml << EOF
#cloud-config
users:
  - name: $USER_NAME
    shell: /bin/bash
    sudo: ['ALL=(ALL) NOPASSWD:ALL']
    groups: sudo,users
    ssh_authorized_keys:
      - $(cat "$SSH_KEY_PATH")

# Установка hostname
hostname: bastion-host
fqdn: bastion-host

EOF

yc compute instance create \
  --name bastion-host \
  --zone $ZONE \
  --platform-id standard-v2 \
  --cores 2 \
  --memory 1 \
  --core-fraction 5 \
  --folder-id $FOLDER_ID \
  --network-interface subnet-name=$SUBNET_EXTERNAL,nat-address=$BASTION_IP \
  --network-interface subnet-name=$SUBNET_INTERNAL \
  --create-boot-disk image-folder-id=standard-images,image-family=$IMAGE_FAMILY,size=10 \
  --metadata-from-file user-data=cloud-config-temp.yaml \
  --async \
  --preemptible  # <-- КЛЮЧЕВОЙ ФЛАГ: делаем ВМ прерываемой

# 4. Создание внутренних хостов (только во внутренней сети)
# for i in 1 2; do
for i in 1; do
  echo "🔒 Создание internal-host-$i..."
  HOST_NAME="internal-host-$i"

  cat > cloud-config-temp.yaml << EOF
#cloud-config
users:
  - name: $USER_NAME
    shell: /bin/bash
    sudo: ['ALL=(ALL) NOPASSWD:ALL']
    groups: sudo,users
    ssh_authorized_keys:
      - $(cat "$SSH_KEY_PATH")

# Установка hostname
hostname: $HOST_NAME
fqdn: $HOST_NAME

EOF

  yc compute instance create \
    --name $HOST_NAME \
    --zone $ZONE \
    --platform-id standard-v2 \
    --cores 2 \
    --memory 1 \
    --core-fraction 5 \
    --folder-id $FOLDER_ID \
    --network-interface subnet-name=$SUBNET_INTERNAL \
    --create-boot-disk image-folder-id=standard-images,image-family=$IMAGE_FAMILY,size=10 \
    --metadata-from-file user-data=cloud-config-temp.yaml \
    --async \
    --preemptible  # <-- КЛЮЧЕВОЙ ФЛАГ: делаем ВМ прерываемой
done

rm -f cloud-config-temp.yaml



echo "------------------------------------------------------------"
echo "✅ Инфраструктура готова."
echo ""

yc vpc net list
yc vpc subnet list
yc compute instance list --folder-id $FOLDER_ID
