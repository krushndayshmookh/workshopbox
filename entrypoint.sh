#!/bin/bash
USERNAME=${BOX_USER:-student}
PASSWORD=${BOX_PASS:-changeme}

useradd -m -s /bin/bash -G sudo "$USERNAME" 2>/dev/null || true
echo "$USERNAME:$PASSWORD" | chpasswd
echo "$USERNAME ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/$USERNAME
chmod 440 /etc/sudoers.d/$USERNAME

ssh-keygen -A
exec /usr/sbin/sshd -D
