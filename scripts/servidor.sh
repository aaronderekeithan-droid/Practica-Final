#!/bin/bash
set -e
export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get install -y openssh-server apache2

id admin >/dev/null 2>&1 || useradd -m -s /bin/bash admin
echo 'admin:Itla0800' | chpasswd
usermod -aG sudo admin

mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/00-lab.conf <<'CONF'
PasswordAuthentication yes
KexAlgorithms +diffie-hellman-group14-sha1
HostKeyAlgorithms +ssh-rsa
CONF
sshd -t
systemctl enable ssh apache2
systemctl restart ssh apache2

mkdir -p /etc/cloud/cloud.cfg.d
echo 'network: {config: disabled}' > /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
mkdir -p /root/netplan-anterior
mv /etc/netplan/*.yaml /root/netplan-anterior/ 2>/dev/null || true
cat > /etc/netplan/01-lab.yaml <<'NETPLAN'
network:
  version: 2
  ethernets:
    eth0:
      dhcp4: no
      addresses: [10.8.26.10/24]
      gateway4: 10.8.26.1
      nameservers:
        addresses: [8.8.8.8]
NETPLAN
chmod 600 /etc/netplan/01-lab.yaml
netplan apply
