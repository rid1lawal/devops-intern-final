#!/bin/bash
set -euo pipefail

current_user=$(whoami)
user_id=$(id -u)
kernel_release=$(uname -r)
hostname=$(uname -n)
system_date=$(date -I)
disk_usage=$(df -h)
memory_usage=$(free -h)
docker_daemon_status=$(systemctl is-active docker || true)
echo "Current user: $current_user"
echo "User ID: $user_id"
echo "Kernel release: $kernel_release"
echo "Hostname: $hostname"
echo "System date: $system_date"
echo "Disk usage: $disk_usage"
echo "Memory usage: $memory_usage"
echo "Docker daemon status: $docker_daemon_status"